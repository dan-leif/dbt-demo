{#
  Helpers for Active Directory's raw formats. Each returns a SQL expression.
  Where DuckDB and SQL Server need different SQL, the macro uses adapter.dispatch:
  dbt calls duckdb__<name> or sqlserver__<name> to match the target, else default__<name>.
#}

{# Windows FILETIME (100-ns ticks since 1601-01-01 UTC) -> timestamp, to the second.
   0 and 9223372036854775807 mean "never" in AD, so they become null. #}
{% macro filetime_to_timestamp(column_name) -%}
    case
        when {{ column_name }} is null or {{ column_name }} = 0 or {{ column_name }} = 9223372036854775807 then null
        else {{ adapter.dispatch('filetime_seconds_to_timestamp')('(' ~ column_name ~ ' / 10000000 - 11644473600)') }}
    end
{%- endmacro %}

{% macro default__filetime_seconds_to_timestamp(unix_seconds) -%}
    make_timestamp(cast({{ unix_seconds }} as bigint) * 1000000)
{%- endmacro %}

{% macro sqlserver__filetime_seconds_to_timestamp(unix_seconds) -%}
    dateadd(second, cast({{ unix_seconds }} as int), cast('1970-01-01' as datetime2(0)))
{%- endmacro %}

{# A distinguished name made comparable: trimmed, no spaces after commas, lower case.
   AD compares DNs case-insensitively, so 'CN=Ava Lowe,OU=Sales' = 'cn=ava lowe, ou=sales'. #}
{% macro normalize_dn(column_name) -%}
    lower(replace(replace(trim({{ column_name }}), ', ', ','), ' ,', ','))
{%- endmacro %}

{# A true/false condition about the flags number: true when bit flag `bit` is set. #}
{% macro has_flag(column_name, bit) -%}
    (({{ column_name }} & {{ bit }}) <> 0)
{%- endmacro %}

{# Turns a condition into a yes/no column: boolean in DuckDB, bit (1/0) in SQL Server,
   which has no boolean column type. Compare the result with = 1 / = 0 so it works in both. #}
{% macro as_bool(condition) -%}
    cast(case when {{ condition }} then 1 else 0 end as {{ adapter.dispatch('bool_type')() }})
{%- endmacro %}

{% macro default__bool_type() %}boolean{% endmacro %}
{% macro sqlserver__bool_type() %}bit{% endmacro %}

{# The keyword that starts a recursive CTE: DuckDB (and Postgres) need "with recursive",
   SQL Server just "with". #}
{% macro with_recursive() -%}
    {{ adapter.dispatch('with_recursive')() }}
{%- endmacro %}

{% macro default__with_recursive() %}with recursive{% endmacro %}
{% macro sqlserver__with_recursive() %}with{% endmacro %}
