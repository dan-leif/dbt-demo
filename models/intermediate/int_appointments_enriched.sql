{#
  Incremental model. The first run (or --full-refresh) builds the whole table.
  Later runs only read appointments whose updated_at is newer than the newest one
  already in the table, and merge them in on appointment_id (update or insert).
#}
{{
    config(
        materialized='incremental',
        unique_key='appointment_id',
        incremental_strategy='delete+insert',
        on_schema_change='append_new_columns'
    )
}}

with appointments as (
    select * from {{ ref('stg_appointments') }}
    {% if is_incremental() %}
    where updated_at > (select coalesce(max(updated_at), '1900-01-01'::timestamp) from {{ this }})
    {% endif %}
),

patients as (
    select * from {{ ref('stg_patients') }}
),

providers as (
    select * from {{ ref('stg_providers') }}
)

select
    a.appointment_id,
    a.scheduled_at,
    cast(a.scheduled_at as date)                         as appointment_date,
    date_trunc('month', a.scheduled_at)::date            as appointment_month,
    a.status,
    a.status = 'no_show'                                 as is_no_show,
    a.status = 'cancelled'                               as is_cancelled,
    a.status = 'completed'                               as is_completed,
    a.visit_type,
    a.fee,
    a.patient_id,
    p.first_name || ' ' || p.last_name                   as patient_name,
    p.sex                                                as patient_sex,
    {{ age_band('p.date_of_birth', 'cast(a.scheduled_at as date)') }} as patient_age_band_at_visit,
    a.provider_id,
    d.provider_name,
    d.specialty,
    a.updated_at
from appointments a
left join patients p using (patient_id)
left join providers d using (provider_id)
