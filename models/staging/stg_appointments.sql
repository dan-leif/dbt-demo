-- One row per appointment. The export holds one appointment twice (two updates):
-- keep the latest. Status spellings are mapped to four values, fees parsed to numbers.
with source as (
    select * from {{ ref('raw_appointments') }}
),

cleaned as (
    select
        upper(trim(appointment_id))                               as appointment_id,
        upper(trim(patient_id))                                   as patient_id,
        upper(trim(provider_id))                                  as provider_id,
        cast(scheduled_at as timestamp)                           as scheduled_at,
        case regexp_replace(lower(trim(status)), '[^a-z]', '', 'g')
            when 'completed' then 'completed'
            when 'noshow'    then 'no_show'
            when 'cancelled' then 'cancelled'
            when 'canceled'  then 'cancelled'
            when 'scheduled' then 'scheduled'
            else lower(trim(status))  -- unknown spelling: keep it, so the accepted_values test flags it
        end                                                       as status,
        lower(trim(visit_type))                                   as visit_type,
        try_cast(replace({{ clean_text('fee') }}, '$', '') as decimal(10, 2)) as fee,
        cast(updated_at as timestamp)                             as updated_at
    from source
)

select *
from cleaned
qualify row_number() over (partition by appointment_id order by updated_at desc) = 1
