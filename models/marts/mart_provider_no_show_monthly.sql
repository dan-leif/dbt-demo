-- No-show rate per provider per month. Only appointments whose outcome is known
-- (completed or no-show) count towards the rate; cancellations and future
-- bookings are reported but left out of the denominator.
with appts as (
    select * from {{ ref('int_appointments_enriched') }}
)

select
    provider_id,
    provider_name,
    specialty,
    appointment_month,
    count(*)                                              as booked_appointments,
    count(*) filter (where is_completed)                  as completed_appointments,
    count(*) filter (where is_no_show)                    as no_show_appointments,
    count(*) filter (where is_cancelled)                  as cancelled_appointments,
    count(*) filter (where is_completed or is_no_show)    as attended_or_missed,
    round(
        count(*) filter (where is_no_show)::double
        / nullif(count(*) filter (where is_completed or is_no_show), 0),
        4)                                                as no_show_rate
from appts
group by all
