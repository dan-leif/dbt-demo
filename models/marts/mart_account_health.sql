-- One row per user account with simple yes/no risk flags an auditor would ask
-- about, plus a count and a readable list of what was found.
with users as (
    select * from {{ ref('int_ad_users_enriched') }}
),

as_of as (
    -- measure everything from the extract's load time, not from today
    select max(loaded_at) as as_of_at from users
),

access as (
    select
        user_guid,
        sum(case when access_type = 'direct' then 1 else 0 end)                         as direct_groups,
        count(*)                                                                          as effective_groups,
        max(case when group_name in ('Domain Admins', 'GG-IT-Admins') then 1 else 0 end)  as privileged_groups
    from {{ ref('mart_user_access') }}
    group by user_guid
),

flags as (
    select
        u.user_guid,
        u.account_name,
        u.display_name,
        u.department,
        u.account_type,
        u.job_title,
        u.manager_name,
        u.is_enabled,
        u.created_at,
        u.last_logon_at,
        {{ dbt.datediff('u.last_logon_at', 'a0.as_of_at', 'day') }}                        as days_since_logon,
        u.password_last_set_at,
        {{ dbt.datediff('u.password_last_set_at', 'a0.as_of_at', 'day') }}                 as password_age_days,
        u.account_expires_at,
        coalesce(ac.direct_groups, 0)                                                       as direct_groups,
        coalesce(ac.effective_groups, 0)                                                    as effective_groups,
        {{ as_bool('ac.privileged_groups = 1') }}                                           as is_privileged,

        -- a missing date (never logged on, never expires) makes the condition "no"
        {{ as_bool("u.is_enabled = 1 and u.last_logon_at < "
                   ~ dbt.dateadd('day', -var('stale_after_days'), 'a0.as_of_at')) }}         as is_stale,
        {{ as_bool("u.is_enabled = 1 and u.last_logon_at is null and u.created_at < "
                   ~ dbt.dateadd('day', -30, 'a0.as_of_at')) }}                              as never_logged_on,
        {{ as_bool('u.is_enabled = 1 and u.account_expires_at < a0.as_of_at') }}             as expired_but_enabled,
        u.password_never_expires,
        u.password_not_required,
        {{ as_bool('u.is_enabled = 0 and coalesce(ac.direct_groups, 0) > 0') }}              as disabled_with_groups
    from users u
    cross join as_of a0
    left join access ac on ac.user_guid = u.user_guid
)

select
    *,
    ( cast(is_stale as int) + cast(never_logged_on as int) + cast(expired_but_enabled as int)
    + cast(password_never_expires as int) + cast(password_not_required as int)
    + cast(disabled_with_groups as int) )                                                   as risk_count,
    concat_ws(', ',
        case when is_stale = 1 then 'stale' end,
        case when never_logged_on = 1 then 'never logged on' end,
        case when expired_but_enabled = 1 then 'expired but enabled' end,
        case when password_never_expires = 1 then 'password never expires' end,
        case when password_not_required = 1 then 'password not required' end,
        case when disabled_with_groups = 1 then 'disabled but still in groups' end
    )                                                                                       as risk_reasons
from flags
