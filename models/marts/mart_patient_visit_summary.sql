-- One row per patient, with their visit history up to the as_of_date var.
with patients as (
    select * from {{ ref('stg_patients') }}
),

appts as (
    select * from {{ ref('int_appointments_enriched') }}
),

per_patient as (
    select
        patient_id,
        count(*)                                           as total_appointments,
        count(*) filter (where is_completed)               as completed_visits,
        count(*) filter (where is_no_show)                 as no_shows,
        count(*) filter (where is_cancelled)               as cancellations,
        min(appointment_date) filter (where is_completed)  as first_visit_date,
        max(appointment_date) filter (where is_completed)  as last_visit_date,
        count(distinct provider_id)                        as distinct_providers,
        coalesce(sum(fee) filter (where is_completed), 0)  as total_billed
    from appts
    group by patient_id
)

select
    p.patient_id,
    p.first_name || ' ' || p.last_name                                  as patient_name,
    p.sex,
    {{ age_band('p.date_of_birth', "cast('" ~ var('as_of_date') ~ "' as date)") }} as age_band,
    coalesce(pp.total_appointments, 0)                                  as total_appointments,
    coalesce(pp.completed_visits, 0)                                    as completed_visits,
    coalesce(pp.no_shows, 0)                                            as no_shows,
    coalesce(pp.cancellations, 0)                                       as cancellations,
    round(pp.no_shows::double / nullif(pp.completed_visits + pp.no_shows, 0), 4) as no_show_rate,
    pp.first_visit_date,
    pp.last_visit_date,
    coalesce(pp.distinct_providers, 0)                                  as distinct_providers,
    coalesce(pp.total_billed, 0)                                        as total_billed
from patients p
left join per_patient pp using (patient_id)
