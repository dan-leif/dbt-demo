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
        count(*) filter (where access_type = 'direct')                         as direct_groups,
        count(*)                                                                as effective_groups,
        bool_or(group_name in ('Domain Admins', 'GG-IT-Admins'))                as is_privileged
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
        date_diff('day', u.last_logon_at, a0.as_of_at)                         as days_since_logon,
        u.password_last_set_at,
        date_diff('day', u.password_last_set_at, a0.as_of_at)                  as password_age_days,
        u.account_expires_at,
        coalesce(ac.direct_groups, 0)                                           as direct_groups,
        coalesce(ac.effective_groups, 0)                                        as effective_groups,
        coalesce(ac.is_privileged, false)                                       as is_privileged,

        -- coalesce: a missing date (never logged on, never expires) means "no", not "unknown"
        coalesce(u.is_enabled and u.last_logon_at
                 < a0.as_of_at - to_days({{ var('stale_after_days') }}), false)  as is_stale,
        coalesce(u.is_enabled and u.last_logon_at is null
                 and u.created_at < a0.as_of_at - interval 30 day, false)       as never_logged_on,
        coalesce(u.is_enabled and u.account_expires_at < a0.as_of_at, false)    as expired_but_enabled,
        u.password_never_expires,
        u.password_not_required,
        not u.is_enabled and coalesce(ac.direct_groups, 0) > 0                  as disabled_with_groups
    from users u
    cross join as_of a0
    left join access ac using (user_guid)
)

select
    *,
    ( is_stale::int + never_logged_on::int + expired_but_enabled::int + password_never_expires::int
    + password_not_required::int + disabled_with_groups::int )                  as risk_count,
    concat_ws(', ',
        case when is_stale then 'stale' end,
        case when never_logged_on then 'never logged on' end,
        case when expired_but_enabled then 'expired but enabled' end,
        case when password_never_expires then 'password never expires' end,
        case when password_not_required then 'password not required' end,
        case when disabled_with_groups then 'disabled but still in groups' end
    )                                                                           as risk_reasons
from flags
