-- One row per provider: specialty casing and spaces fixed, hire date cast.
select
    upper(trim(provider_id))          as provider_id,
    trim(provider_name)               as provider_name,
    {{ title_case('specialty') }}     as specialty,   -- '  CARDIOLOGY ' -> 'Cardiology'
    cast(hired_on as date)            as hired_on
from {{ ref('raw_providers') }}
