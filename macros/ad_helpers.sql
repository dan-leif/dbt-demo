{#
  Helpers for Active Directory's raw formats. Each returns a SQL expression.
#}

{# Windows FILETIME (100-ns ticks since 1601-01-01 UTC) -> timestamp.
   0 and 9223372036854775807 mean "never" in AD, so they become null. #}
{% macro filetime_to_timestamp(column_name) -%}
    case
        when {{ column_name }} is null or {{ column_name }} = 0 or {{ column_name }} = 9223372036854775807 then null
        else make_timestamp(({{ column_name }} // 10) - 11644473600000000)
    end
{%- endmacro %}

{# A distinguished name made comparable: trimmed, no spaces after commas, lower case.
   AD compares DNs case-insensitively, so 'CN=Ava Lowe,OU=Sales' = 'cn=ava lowe, ou=sales'. #}
{% macro normalize_dn(column_name) -%}
    lower(regexp_replace(trim({{ column_name }}), '\s*,\s*', ',', 'g'))
{%- endmacro %}

{# True when bit flag `bit` is set in an integer such as userAccountControl. #}
{% macro has_flag(column_name, bit) -%}
    (({{ column_name }} & {{ bit }}) <> 0)
{%- endmacro %}
