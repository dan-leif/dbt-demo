{#
  age_band(birth_date, as_of)
  Turns a date of birth into an age band label, as of a given date.
  Used in int_appointments_enriched (age at the visit) and in
  mart_patient_visit_summary (age today). Both are SQL expressions.
#}
{% macro age_band(birth_date, as_of) -%}
    {%- set age -%}
        (date_diff('year', {{ birth_date }}, {{ as_of }})
         - case when strftime({{ as_of }}, '%m%d') < strftime({{ birth_date }}, '%m%d') then 1 else 0 end)
    {%- endset -%}
    case
        when {{ birth_date }} is null then 'unknown'
        when {{ age }} < 18 then '0-17'
        when {{ age }} < 35 then '18-34'
        when {{ age }} < 50 then '35-49'
        when {{ age }} < 65 then '50-64'
        else '65+'
    end
{%- endmacro %}
