{#
  By default dbt names a custom schema "<target schema>_<custom>" (main_staging).
  This override uses the custom name as is (staging, intermediate, marts, raw),
  which reads better in a single-user DuckDB file.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}{{ target.schema }}{%- else -%}{{ custom_schema_name | trim }}{%- endif -%}
{%- endmacro %}
