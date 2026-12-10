{# Trim a text column; empty strings become null. #}
{% macro clean_text(column_name) -%}
    nullif(trim({{ column_name }}), '')
{%- endmacro %}

{# Trim, then capitalise the first letter of each word: '  rIVERTON ' -> 'Riverton'. #}
{% macro title_case(column_name) -%}
    list_aggregate(
        list_transform(string_split(lower({{ clean_text(column_name) }}), ' '),
                       lambda w: upper(left(w, 1)) || substr(w, 2)),
        'string_agg', ' ')
{%- endmacro %}
