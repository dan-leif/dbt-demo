# dbt-demo: a clinic analytics project for learning dbt

A small, complete [dbt](https://docs.getdbt.com/) project that runs on your laptop with
[DuckDB](https://duckdb.org/). You don't need a database server, a cloud account or any credentials.
The data is a **fake** clinic (patients, providers, appointments) made up by a script. None of it is real.

What you'll see:

- **Seeds**: CSV files loaded into the database
- **Three layers of models**: staging → intermediate → marts, all wired together with `ref()`
- **An incremental model** that only processes new or changed rows
- **Jinja macros**: reusable SQL snippets, including an age-band calculation
- **Tests**: `unique`, `not_null`, `accepted_values`, `relationships`, a custom generic test and a singular test
- **Docs**: descriptions for every mart column, published as one static HTML page in `docs/index.html`

---

## Setup on Windows (PowerShell + venv)

You need Python 3.10–3.13 ([python.org](https://www.python.org/downloads/) or `winget install Python.Python.3.12`).

```powershell
git clone https://github.com/dan-leif/dbt-demo.git
cd dbt-demo
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

If PowerShell refuses to run `Activate.ps1`, allow local scripts for your user once:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

Tell dbt the connection settings are in this folder. Run this in each new terminal, or set it permanently in your user environment variables:

```powershell
$env:DBT_PROFILES_DIR = "."
```

Check it works:

```powershell
dbt debug
```

The last line should say `All checks passed!`.

> macOS / Linux: `python3 -m venv .venv && source .venv/bin/activate`, then `export DBT_PROFILES_DIR=.`.

## Run it

```powershell
dbt seed        # load the CSVs in seeds/ into the database (schema "raw")
dbt build       # run every model and every test, in dependency order
```

`dbt build` should end with `Done. PASS=39 WARN=0 ERROR=0`. Everything lands in one file, `clinic.duckdb`, which git ignores.

Other useful commands:

| Command | What it does |
|---|---|
| `dbt run` | build models only (no tests) |
| `dbt test` | run tests only |
| `dbt build -s stg_patients` | one model and its tests |
| `dbt build -s stg_patients+` | that model and everything downstream of it |
| `dbt build -s +mart_patient_visit_summary` | that model and everything it depends on |
| `dbt build --full-refresh` | rebuild incremental models from scratch |
| `dbt compile -s int_appointments_enriched` | show the SQL after Jinja runs (in `target/compiled/`) |
| `dbt docs generate` then `dbt docs serve` | browse the docs and lineage graph at http://localhost:8080 |
| `dbt clean` | delete `target/` |

To look at the data yourself:

```powershell
python -c "import duckdb; print(duckdb.connect('clinic.duckdb').sql('select * from marts.mart_provider_no_show_monthly limit 10'))"
```

---

## How the project is laid out

```
seeds/                  raw CSVs + their descriptions (_seeds.yml)
models/
  staging/              stg_*  - one view per seed: rename, cast, clean
  intermediate/         int_*  - joins and business logic (incremental)
  marts/                mart_* - final tables people query
macros/                 reusable Jinja/SQL
tests/                  singular tests (plain SQL)
scripts/                generate_seeds.py - makes the fake data
docs/index.html         static docs site
dbt_project.yml         project settings: folders, materializations, schemas, vars
profiles.yml            connection: a local DuckDB file
```

### Seeds (`seeds/`)

dbt loads small CSVs with `dbt seed`. `dbt_project.yml` loads every column as text (`+column_types`),
so all the cleaning happens in SQL where you can see it. The data is messy on purpose:

- names and cities in random case with stray spaces (`UMA`, `  Reyes `, `hillcrest`)
- sex written as `F`, `f`, `Female`, ` M`, `male` or left blank
- dates of birth in three formats (`1972-03-16`, `03/16/1972`, `1972/03/16`)
- appointment statuses spelled 14 ways (`No-Show`, `NOSHOW`, `no show`, `Canceled`, `completed `, ...)
- fees as text (`$120`, `120.00`, `120`, blank)
- one appointment exported twice, plus ids with lowercase letters or a leading space

To make different fake data, edit and re-run `python scripts/generate_seeds.py`, then `dbt seed`.
It uses a fixed random seed, so the output is the same every time until you change the script.

### Staging (`models/staging/`, views)

There's one model per seed and each one reads its seed with `ref('raw_...')`. Staging models only
**rename, cast and clean**. They don't join anything:

- `stg_patients`: title-cases names, maps sex to `F`/`M`/`U`, parses all three date formats, lowercases emails, formats phone numbers
- `stg_providers`: fixes specialty casing
- `stg_appointments`: maps the 14 status spellings to 4 values (`completed`, `no_show`, `cancelled`, `scheduled`), turns fee text into a number, and keeps only the latest row for each `appointment_id` (`qualify row_number() ...`)

They're built as **views**, so they cost nothing to store and always show the current seed data.

### Intermediate (`models/intermediate/`, incremental)

`int_appointments_enriched` joins each appointment to its patient and provider. It adds true/false
outcome flags (`is_no_show`, ...) and the patient's age band at the time of the visit.

This is the **incremental** model:

```sql
{{ config(materialized='incremental', unique_key='appointment_id', incremental_strategy='delete+insert') }}
...
{% if is_incremental() %}
where updated_at > (select max(updated_at) from {{ this }})
{% endif %}
```

- The first run, or any run with `--full-refresh`, builds the whole table.
- Later runs only read appointments with a newer `updated_at`. Rows with the same `appointment_id` are replaced and new ones are added.
- `{{ this }}` means "this model's existing table". Run `dbt compile -s int_appointments_enriched` to see the SQL dbt generates.

### Marts (`models/marts/`, tables)

These are the tables an analyst or a dashboard would use. Every column has a description in `_marts.yml`.

- `mart_provider_no_show_monthly`: one row per provider per month, with booked, completed, no-show
  and cancelled counts, and the **no-show rate** = no-shows ÷ (completed + no-shows). Cancellations and
  future bookings are counted but left out of the rate.
- `mart_patient_visit_summary`: one row per patient, with total, completed, no-show and cancelled
  counts, their no-show rate, first and last visit, how many providers they've seen, total billed,
  and their age band today.

"Today" is the `as_of_date` variable in `dbt_project.yml`, so results are the same on every run.
Override it like this: `dbt build --vars "{as_of_date: '2026-12-31'}"`.

### Macros (`macros/`)

Macros are Jinja functions that write SQL for you.

- `age_band(birth_date, as_of)`: gives a band (`0-17`, `18-34`, `35-49`, `50-64`, `65+`, `unknown`).
  Used twice: age at the visit (intermediate) and age today (patient mart).
- `clean_text(col)` / `title_case(col)`: trim, turn empty strings into null, capitalise each word.
- `generate_schema_name`: overrides a dbt built-in so the schemas are called `staging` / `marts`
  instead of `main_staging` / `main_marts`.
- `test_unique_combination.sql`: a **custom generic test** (`{% test %}`), used on the
  provider-month mart to check that each provider + month pair appears only once.

### Tests

Generic tests are listed in the YAML files next to the models:

| Test | Example | Fails when |
|---|---|---|
| `unique` | `stg_patients.patient_id` | an id appears twice |
| `not_null` | `int_appointments_enriched.patient_name` | a value is missing (here: a join didn't match) |
| `accepted_values` | `stg_appointments.status` | a value isn't in the list |
| `relationships` | `stg_appointments.provider_id` → `stg_providers` | an id points at nothing |

A **singular test** is a SQL file in `tests/` that selects the bad rows: zero rows means it passes.
`assert_no_show_rate_between_0_and_1.sql` is one.

`dbt build` runs each model's tests right after building it. If a test fails, the models downstream are skipped.

### Docs

```powershell
dbt docs generate --static
Copy-Item target\static_index.html docs\index.html
```

`--static` writes one self-contained HTML file with the model list, column descriptions,
tests and lineage graph built in. Commit `docs/index.html` and turn on **GitHub Pages** (Settings → Pages →
Deploy from a branch → `main` / `/docs`). GitHub Pages needs a public repo, or a paid plan for a private one.
You can also double-click `docs/index.html` to open it locally.

---

## Try this

### 1. Break a test on purpose

Open `seeds/raw_appointments.csv` and change one status to something new, e.g. `rescheduled`. Then:

```powershell
dbt seed
dbt build
```

`accepted_values_stg_appointments_status...` fails, and the intermediate model and marts are **skipped**:
bad data doesn't flow downstream. To see the rows that failed:

```powershell
dbt test -s stg_appointments --store-failures
```

This saves the failing rows in a table. The output tells you its name.

Now fix it the right way. Either map `rescheduled` in `stg_appointments.sql`, or add it to the
accepted values in `_staging.yml`. Rebuild until everything passes again.

Other things to break: change a `provider_id` in the appointments CSV to `D999` (fails `relationships`),
or duplicate a line in `raw_patients.csv` (fails `unique`).

### 2. Add a new model

Add a mart for no-show rate by **visit type and age band**. Create `models/marts/mart_no_show_by_segment.sql`:

```sql
select
    visit_type,
    patient_age_band_at_visit as age_band,
    count(*) filter (where is_no_show) as no_shows,
    count(*) filter (where is_completed or is_no_show) as attended_or_missed,
    round(count(*) filter (where is_no_show)::double
          / nullif(count(*) filter (where is_completed or is_no_show), 0), 4) as no_show_rate
from {{ ref('int_appointments_enriched') }}
group by all
```

Then run it:

```powershell
dbt build -s mart_no_show_by_segment
```

Because it uses `ref()`, dbt knows it depends on the intermediate model. Run
`dbt docs generate` and `dbt docs serve` to see it in the lineage graph. Then add it to `_marts.yml`
with descriptions and a test, e.g. `unique_combination` on `[visit_type, age_band]`.

### 3. Change a model to incremental

`mart_provider_no_show_monthly` rebuilds the whole table every run. Make it incremental so it only
recomputes recent months. Add this to the top of the file:

```sql
{{ config(materialized='incremental', unique_key=['provider_id', 'appointment_month'],
          incremental_strategy='delete+insert') }}
```

Then add this filter inside the `appts` CTE:

```sql
    {% if is_incremental() %}
    where appointment_month >= (select max(appointment_month) - interval 2 month from {{ this }})
    {% endif %}
```

Run `dbt build -s mart_provider_no_show_monthly` twice. The first run says `incremental model`
and builds everything. The second only reprocesses the last few months: open
`target/compiled/clinic/models/marts/mart_provider_no_show_monthly.sql` after each run and look for the
`where appointment_month >= ...` line, which only appears on incremental runs. Run `dbt build --full-refresh -s mart_provider_no_show_monthly` to
rebuild it from scratch.

To watch the existing incremental model pick up a change: edit an appointment's `status` **and** move
its `updated_at` later in `raw_appointments.csv`. Then run `dbt seed` and
`dbt build -s int_appointments_enriched+`. Only that row is reprocessed, and the marts update.
