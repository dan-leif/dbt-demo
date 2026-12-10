-- One row per patient: ids normalised, names title-cased, sex mapped to F/M/U,
-- dates parsed from three formats, empty strings turned into nulls.
select
    upper(trim(patient_id))                                          as patient_id,
    {{ title_case('first_name') }}                                   as first_name,
    {{ title_case('last_name') }}                                    as last_name,
    case lower(trim(sex))
        when 'f' then 'F' when 'female' then 'F'
        when 'm' then 'M' when 'male' then 'M'
        else 'U'
    end                                                              as sex,
    coalesce(
        try_strptime(trim(date_of_birth), '%Y-%m-%d'),
        try_strptime(trim(date_of_birth), '%m/%d/%Y'),
        try_strptime(trim(date_of_birth), '%Y/%m/%d')
    )::date                                                          as date_of_birth,
    lower({{ clean_text('email') }})                                 as email,
    regexp_replace({{ clean_text('phone') }}, '^(\d{3})-?(\d{3})-?(\d{4})$', '\1-\2-\3') as phone,
    {{ title_case('city') }}                                         as city
from {{ ref('raw_patients') }}
