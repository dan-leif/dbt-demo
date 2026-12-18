# dbt-demo: Active Directory analytics with dbt

A small, self-contained [dbt](https://docs.getdbt.com/) project that turns a raw **Active Directory**
extract into tables that answer everyday access questions: **who has access to what**, **which accounts
are risky**, and **which groups need cleanup**.

It runs on your laptop with [DuckDB](https://duckdb.org/), with no server, cloud account or credentials,
and the same models also build into **SQL Server** (free LocalDB), so you can browse everything in SSMS.
The AD data is **fake**: the domain is `corp.example.com` and every person and group is invented by a script.

![What the project does](images/overview.svg)

**Browse the docs and lineage graph:** https://dan-leif.github.io/dbt-demo/
**Column-level lineage:** https://dan-leif.github.io/dbt-demo/lineage/
(`images/overview.png` is the same picture for slides.)

---

## The idea in one paragraph

At work, AD is already copied into a "bronze" table as-is: AD's own column names, Windows timestamp
numbers, account settings packed into bit flags, group membership stored as long distinguished names.
dbt takes it from there in three steps. **Clean** makes it readable, **connect** joins users, managers
and nested groups, and **answer** builds the final tables people use. Each step is a plain SQL file, and
tests run after every step. Documentation, including a dependency graph, is generated automatically.

## What's in the data

Three seed files (CSVs in `seeds/`), shaped like an AD extract:

| Seed | Rows | What it is |
|---|---|---|
| `raw_ad_users` | 190 | User accounts: `sAMAccountName`, `distinguishedName`, `manager`, `userAccountControl`, `lastLogonTimestamp`, ... |
| `raw_ad_groups` | 35 | Groups: name, `groupType` (scope + security/distribution), owner (`managedBy`) |
| `raw_ad_group_members` | 301 | One row per group + member. A member can be a user or another group |

Problems planted on purpose for dbt to find and fix:

- department spelled many ways (`FIN`, `finance `, `I.T.` ...)
- the same name written in different case or spacing in different tables
- 16 people who left (disabled) but are still in groups, one of them a Domain Admin
- 9 stale accounts, 4 never used, 3 contractors past their expiry date and still enabled
- service accounts whose password never expires
- 4 memberships pointing at accounts that no longer exist
- 2 empty groups

To change the fake data, edit `scripts/generate_seeds.py`, run `python scripts/generate_seeds.py`,
then `dbt seed`. The script always produces the same files until you change it.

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

Tell dbt its connection settings are in this folder. Do this in each new terminal, or set it permanently in your user environment variables:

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
dbt seed      # load the three CSVs into the database (schema "bronze")
dbt build     # build every model and run every test, in dependency order
```

`dbt build` ends with `Done. PASS=55 WARN=2 ERROR=0`. The two warnings are planted findings (deleted
members, disabled admins) that dbt reports without stopping the build. Everything lands in one local
file, `ad_demo.duckdb`.

## Run it on SQL Server (LocalDB) and browse it in SSMS

The same models build into SQL Server with one flag. **LocalDB** is Microsoft's free, lightweight
SQL Server for developers: the same engine and T-SQL, it runs only for your Windows user, and it starts
when something connects.

**One-time setup**

1. **LocalDB:** check whether you have it with `sqllocaldb info`. If you get "not recognized", install it
   from the SQL Server Express installer: choose *Download Media* → *LocalDB*. Visual Studio often
   installs it too.
2. **ODBC Driver 18 for SQL Server**, which dbt uses to connect: `winget install Microsoft.msodbcsql.18`.
3. Start the instance and create the database. This needs no admin rights. If several versions are
   installed, use the newest `SqlLocalDB.exe` under `C:\Program Files\Microsoft SQL Server\<nnn>\Tools\Binn`.

```powershell
sqllocaldb start MSSQLLocalDB
sqlcmd -S "(localdb)\MSSQLLocalDB" -E -Q "if db_id('ad_demo') is null create database ad_demo"
```

   If you don't have `sqlcmd`, open SSMS, connect to `(localdb)\MSSQLLocalDB` and run
   `create database ad_demo`.

**Build**

```powershell
dbt seed --target sqlserver
dbt build --target sqlserver
```

**Look at it in SSMS:** connect to server `(localdb)\MSSQLLocalDB` with Windows Authentication.
Then open *Databases → ad_demo → Tables*. The schemas match the layers: `bronze.raw_ad_*`,
`staging.stg_ad_*` (views), `intermediate.int_ad_*` and `marts.mart_*`. For example:

```sql
select account_name, display_name, risk_reasons
from ad_demo.marts.mart_account_health
where risk_count > 0
order by risk_count desc;
```

VS Code works too: in the *SQL Server (mssql)* extension, connect to the same server name.
The connection settings are the `sqlserver` target in `profiles.yml`. Starter queries to paste/open: `analyses/explore_in_ssms.sql`.

**How one set of SQL runs on both:** most of the SQL is plain SQL that both databases accept. Where
they genuinely differ, a macro hides it. dbt's `adapter.dispatch` picks the right version for the
target (`default__...` for DuckDB, `sqlserver__...` for SQL Server):

| Difference | DuckDB | SQL Server | Macro |
|---|---|---|---|
| yes/no columns | `boolean` | `bit` (1/0) | `as_bool(...)` |
| FILETIME → timestamp | `make_timestamp` | `dateadd` from 1970 | `filetime_to_timestamp` |
| recursive CTE keyword | `with recursive` | `with` | `with_recursive()` |
| date maths, text search | | | dbt's built-in `dbt.datediff`, `dbt.dateadd`, `dbt.position` |

Because SQL Server has no true/false type, yes/no columns are compared with `= 1` / `= 0` everywhere.

## How to look at the results

- **Raw data:** open any CSV in [`seeds/`](seeds) on GitHub. GitHub shows CSVs as searchable tables.
- **Docs site:** https://dan-leif.github.io/dbt-demo/. The **Project** tab on the left lists
  models by folder, and **Database** lists them by schema. Click a model for its description, columns,
  tests and SQL.
- **Lineage graph:** on the docs site, click the round button at the bottom right
  (**View Lineage Graph**). It shows how every table feeds the next, from the seeds to the marts. Open a
  model first and the graph centres on it.
- **Query the tables yourself**, after `dbt build`:

```powershell
python -c "import duckdb; print(duckdb.connect('ad_demo.duckdb').sql('select account_name, risk_reasons from marts.mart_account_health where risk_count > 0'))"
```

  Or open `ad_demo.duckdb` in any tool that reads DuckDB (DBeaver, the DuckDB CLI, VS Code extensions).

- **Column lineage:** https://dan-leif.github.io/dbt-demo/lineage/ shows where every column comes
  from and goes to, e.g. `mart_account_health.is_stale` back to AD's raw `lastLogonTimestamp` and
  `userAccountControl`. dbt's own docs only draw tables, so this page is made by
  [dbt-colibri](https://github.com/b-ned/dbt-colibri), a free open-source tool (see below).

---

## The layers

```
seeds/                    bronze: the AD extract as-is
models/staging/           1. clean   - one view per seed (stg_*)
models/intermediate/      2. connect - joins and nested groups (int_*)
models/marts/             3. answer  - final tables (mart_*)
macros/                   reusable SQL snippets (+ _macros.yml: their docs)
tests/                    custom checks (+ _tests.yml: their docs)
scripts/                  generate_seeds.py (fake data), check_docs.py (find undocumented items)
```

### 1. Clean: `models/staging/`

There's one view per seed. These models rename, convert and decode, and never join anything.

- `stg_ad_users`: Windows FILETIME numbers → real dates; `userAccountControl` bits → `is_enabled`,
  `password_never_expires`, `password_not_required`; department spellings merged; `svc_*` accounts
  marked as service accounts.
- `stg_ad_groups`: `groupType` → `group_scope` (global / domain local / universal) and
  `group_category` (security / distribution).
- `stg_ad_group_members`: DNs normalised so they match whatever their case or spacing.

### 2. Connect: `models/intermediate/`

- `int_ad_users_enriched`: each user with their manager's name. This is the **incremental** model:
  after the first build, each run only processes users whose `whenChanged` is newer than last time.
  That's how a daily AD load stays fast.
- `int_ad_memberships_resolved`: follows groups inside groups with a recursive query. If Jane is in
  `GG-Finance-Users`, which is inside `GG-All-Staff`, which is inside `DL-Intranet-Read`, she gets a
  row for all three, with the chain that got her there.

### 3. Answer: `models/marts/`

Every column has a description, which you can see on the docs site.

- `mart_user_access`: one row per user per group they're effectively in. Shows `direct` or `nested`
  access and the `granted_via` chain.
- `mart_account_health`: one row per account, with yes/no flags (stale, never logged on, expired but
  enabled, password never expires, password not required, disabled but still in groups), a
  `risk_count` and readable `risk_reasons`. "Stale" means no logon for 90 days. Change it with
  `dbt build --vars "{stale_after_days: 60}"`.
- `mart_group_summary`: one row per group: owner, direct and nested members, real reach in
  users, how many of them are disabled, members that no longer exist, and whether it's empty.

### Macros: `macros/`

- `filetime_to_timestamp`: AD's 100-nanosecond-ticks-since-1601 → timestamp. 0 and the max value
  mean "never", so they become null.
- `normalize_dn`: makes distinguished names comparable.
- `has_flag`: reads one bit of a flag number such as `userAccountControl`.
- `clean_text`, `title_case`: trim text and turn empty strings into null.
- `generate_schema_name`: names the schemas `bronze` / `staging` / `marts` rather than `main_staging` and so on.
- `test_unique_combination.sql`: a custom test that checks a combination of columns is unique.

### Tests

| Kind | Example | Fails when |
|---|---|---|
| `unique`, `not_null` | `stg_ad_users.user_guid` | an id is duplicated or missing |
| `accepted_values` | `stg_ad_groups.group_scope` | a value isn't in the known list |
| `relationships` | `stg_ad_group_members.group_dn_key` → `stg_ad_groups` | a row points at nothing |
| custom generic | `unique_combination` on user + group | the same pair appears twice |
| singular, **warn** | `tests/members_point_to_real_objects.sql` | reports without stopping the build |

A test that fails stops the models after it from being built, so bad data doesn't flow into the marts.

### Docs

```powershell
dbt docs generate --static
Copy-Item target\static_index.html docs\index.html
```

This makes one self-contained HTML page. GitHub Pages serves `docs/index.html` at the link above, so
commit and push it after changing models or descriptions. For a local copy with live reload, run
`dbt docs generate` and then `dbt docs serve`. The docs' front page comes from `models/overview.md`.

Every model, column, seed, macro, macro argument and custom test has a description. Descriptions
live in the `_*.yml` file next to what they describe. Columns that repeat across layers (the user
columns in staging and intermediate) are written once as **doc blocks** in `models/_column_docs.md`
and pulled in with `description: '{{ doc("is_enabled") }}'`. To find anything undocumented, run:

```powershell
dbt docs generate
python scripts/check_docs.py
```

This lists whatever the docs site would show as "not currently documented" and exits with an error if
it finds anything, so it could also run as a CI check.

### Column lineage page (dbt-colibri)

[dbt-colibri](https://github.com/b-ned/dbt-colibri) reads the files dbt writes in `target/` and works
out, column by column, where each value comes from. It produces one HTML page, like the docs.

```powershell
dbt docs generate
$env:PYTHONIOENCODING = "utf-8"     # colibri prints emoji; the Windows console needs UTF-8
colibri generate --output-dir docs/lineage --disable-telemetry
```

Open `docs/lineage/index.html`, or the published copy at https://dan-leif.github.io/dbt-demo/lineage/.
Search for a column, or pick a model, to see what feeds it and what it feeds.
`--disable-telemetry` stops the page from sending anonymous usage stats.

`requirements.txt` holds the parser it uses, `sqlglot`, at 30.18.0. dbt-colibri 0.3.7 allows any
newer version, but sqlglot 30.19 renamed something colibri relies on, and every model with a `union`
(including the recursive nested-group model) then fails to parse. Remove the pin once colibri is
updated.

Useful commands:

| Command | What it does |
|---|---|
| `dbt build -s mart_account_health` | one model and its tests |
| `dbt build -s +mart_account_health` | that model and everything it depends on |
| `dbt build -s stg_ad_users+` | that model and everything downstream |
| `dbt build --full-refresh` | rebuild the incremental model from scratch |
| `dbt compile -s int_ad_memberships_resolved` | show the final SQL (in `target/compiled/`) |

---

## Try this

### 1. Break a test on purpose

In `seeds/raw_ad_users.csv`, change one user's `department` to `Purchasing`, then run:

```powershell
dbt seed
dbt build
```

`accepted_values_stg_ad_users_department...` fails and everything downstream is **skipped**: bad data
stops at staging. To fix it properly, either add `Purchasing` to the allowed list in
`models/staging/_staging.yml`, or map it to an existing department in `stg_ad_users.sql`. Then rebuild.

Also try: changing a membership row's group DN to a group that doesn't exist (fails `relationships`), or
duplicating a group row (fails `unique`).

### 2. Add a new model

Add a headcount by department. Create `models/marts/mart_department_headcount.sql`:

```sql
select
    department,
    count(*) filter (where is_enabled and account_type = 'person')   as active_people,
    count(*) filter (where not is_enabled)                           as disabled_accounts,
    count(*) filter (where is_stale)                                 as stale_accounts
from {{ ref('mart_account_health') }}
group by department
order by active_people desc
```

```powershell
dbt build -s mart_department_headcount
```

Because it uses `ref()`, dbt knows what it depends on. Regenerate the docs and it appears in the
lineage graph. Add it to `models/marts/_marts.yml` with descriptions and a `unique` test on `department`.

### 3. Change a model to incremental

`mart_user_access` is rebuilt in full every run. To make it incremental, add this at the top of the file:

```sql
{{ config(materialized='incremental', unique_key=['user_guid', 'group_guid'],
          incremental_strategy='delete+insert') }}
```

Run `dbt build -s mart_user_access` twice. The log says `incremental model` and, as written, it still
reprocesses every row: there's no filter yet. Ask yourself what should decide which rows to redo. In AD
a group change bumps the group's `whenChanged`, not the user's. That's the real-world catch with
incremental models: picking the right "what changed" column. `int_ad_users_enriched` shows the simple
case. Undo the change with `dbt build --full-refresh -s mart_user_access` after removing the config.
