-- One row per group: who owns it, how many people it really reaches once nesting
-- is counted, how many of them are disabled, and whether it is empty.
with groups as (
    select * from {{ ref('stg_ad_groups') }}
),

members as (
    select * from {{ ref('stg_ad_group_members') }}
),

users as (
    select dn_key, display_name, is_enabled from {{ ref('stg_ad_users') }}
),

direct as (
    select
        m.group_dn_key,
        sum(case when u.dn_key is not null then 1 else 0 end)                       as direct_user_members,
        sum(case when ng.dn_key is not null then 1 else 0 end)                      as nested_group_members,
        sum(case when u.dn_key is null and ng.dn_key is null then 1 else 0 end)     as unresolved_members
    from members m
    left join users u   on u.dn_key = m.member_dn_key
    left join groups ng on ng.dn_key = m.member_dn_key
    group by m.group_dn_key
),

effective as (
    select
        group_guid,
        count(*)                                             as effective_users,
        sum(case when is_enabled = 1 then 1 else 0 end)     as enabled_users,
        sum(case when is_enabled = 0 then 1 else 0 end)     as disabled_users
    from {{ ref('mart_user_access') }}
    group by group_guid
)

select
    g.group_guid,
    g.group_name,
    g.group_scope,
    g.group_category,
    g.description,
    owner.display_name                                                       as owner_name,
    coalesce(d.direct_user_members, 0)                                       as direct_user_members,
    coalesce(d.nested_group_members, 0)                                      as nested_group_members,
    coalesce(d.unresolved_members, 0)                                        as unresolved_members,
    coalesce(e.effective_users, 0)                                           as effective_users,
    coalesce(e.enabled_users, 0)                                             as enabled_users,
    coalesce(e.disabled_users, 0)                                            as disabled_users,
    {{ as_bool('coalesce(d.direct_user_members, 0) + coalesce(d.nested_group_members, 0) = 0') }} as is_empty,
    {{ as_bool("g.group_name in ('Domain Admins', 'GG-IT-Admins')") }}      as is_privileged
from groups g
left join direct d     on d.group_dn_key = g.dn_key
left join effective e  on e.group_guid = g.group_guid
left join users owner  on owner.dn_key = g.managed_by_dn_key
