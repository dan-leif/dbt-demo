-- One row per AD user account, in plain terms: readable column names, real
-- timestamps instead of FILETIME numbers, the userAccountControl bit flags split
-- into true/false columns, department spellings tidied, DNs normalised for joins.
with source as (
    select * from {{ ref('raw_ad_users') }}
)

select
    lower(objectGUID)                                          as user_guid,
    objectSid                                                  as user_sid,
    lower(sAMAccountName)                                      as account_name,
    lower(userPrincipalName)                                   as user_principal_name,
    {{ normalize_dn('distinguishedName') }}                    as dn_key,
    distinguishedName                                          as distinguished_name,
    {{ clean_text('displayName') }}                            as display_name,
    {{ clean_text('givenName') }}                              as first_name,
    {{ clean_text('sn') }}                                     as last_name,
    lower({{ clean_text('mail') }})                            as email,
    {{ clean_text('employeeID') }}                             as employee_id,
    {{ clean_text('title') }}                                  as job_title,
    case lower(trim(department))
        when 'finance' then 'Finance'       when 'fin' then 'Finance'
        when 'hr' then 'HR'                 when 'human resources' then 'HR'
        when 'it' then 'IT'                 when 'i.t.' then 'IT'
        when 'information technology' then 'IT'
        when 'sales' then 'Sales'
        when 'operations' then 'Operations' when 'ops' then 'Operations'
        when 'legal' then 'Legal'
        when 'marketing' then 'Marketing'   when 'mktg' then 'Marketing'
        when 'executive' then 'Executive'
        when '' then null
        else trim(department)              -- unknown spelling: kept, so a test flags it
    end                                                        as department,
    {{ clean_text('physicalDeliveryOfficeName') }}             as office,
    {{ normalize_dn('nullif(trim(manager), \'\')') }}          as manager_dn_key,
    case when starts_with(lower(sAMAccountName), 'svc_') then 'service' else 'person' end as account_type,
    userAccountControl                                         as user_account_control,
    not {{ has_flag('userAccountControl', 2) }}                as is_enabled,
    {{ has_flag('userAccountControl', 65536) }}                as password_never_expires,
    {{ has_flag('userAccountControl', 32) }}                   as password_not_required,
    whenCreated                                                as created_at,
    whenChanged                                                as changed_at,
    {{ filetime_to_timestamp('lastLogonTimestamp') }}          as last_logon_at,
    {{ filetime_to_timestamp('pwdLastSet') }}                  as password_last_set_at,
    {{ filetime_to_timestamp('accountExpires') }}              as account_expires_at,
    _loaded_at                                                 as loaded_at
from source
