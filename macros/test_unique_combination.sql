{#
  A custom generic test (the same idea as dbt_utils.unique_combination_of_columns,
  written here so the project needs no packages). Passes when no combination of
  the given columns appears more than once.
#}
{% test unique_combination(model, columns) %}
select {{ columns | join(', ') }}, count(*) as n
from {{ model }}
group by {{ columns | join(', ') }}
having count(*) > 1
{% endtest %}
