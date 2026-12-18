-- One row per AD group. groupType packs two facts into one number; here they
-- become group_scope (global / domain local / universal) and group_category
-- (security = grants access, distribution = mailing list only).
select
    lower(objectGUID)                                  as group_guid,
    objectSid                                          as group_sid,
    sAMAccountName                                     as group_name,
    {{ normalize_dn('distinguishedName') }}            as dn_key,
    distinguishedName                                  as distinguished_name,
    {{ clean_text('description') }}                    as description,
    case
        when {{ has_flag('groupType', 2) }} then 'global'
        when {{ has_flag('groupType', 4) }} then 'domain local'
        when {{ has_flag('groupType', 8) }} then 'universal'
    end                                                as group_scope,
    case when groupType < 0 then 'security' else 'distribution' end as group_category,
    groupType                                          as group_type_raw,
    lower({{ clean_text('mail') }})                    as email,
    {{ normalize_dn('nullif(trim(managedBy), \'\')') }} as managed_by_dn_key,
    whenCreated                                        as created_at,
    whenChanged                                        as changed_at,
    _loaded_at                                         as loaded_at
from {{ ref('raw_ad_groups') }}
