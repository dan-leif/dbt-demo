-- Singular test: returns the rows that break the rule; zero rows = pass.
select provider_id, appointment_month, no_show_rate
from {{ ref('mart_provider_no_show_monthly') }}
where no_show_rate < 0 or no_show_rate > 1
