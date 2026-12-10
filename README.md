# dbt-demo

A small, self-contained [dbt](https://www.getdbt.com/) project on DuckDB: no warehouse or credentials needed.

- `seeds/` - raw CSVs (customers, orders, payments)
- `models/staging/` - light cleanup views (`stg_*`)
- `models/marts/` - `orders` and `customers` tables
- `macros/cents_to_dollars.sql` - a tiny macro
- tests: generic (unique, not_null, relationships, accepted_values) + one singular test

## Run it

```powershell
uv venv
.venv\Scripts\activate
uv pip install -r requirements.txt
dbt build --profiles-dir .
```

`dbt build` loads the seeds, builds the models and runs every test. The database is `dbt_demo.duckdb` in this folder.
Docs: `dbt docs generate --profiles-dir .` then `dbt docs serve --profiles-dir .`.
