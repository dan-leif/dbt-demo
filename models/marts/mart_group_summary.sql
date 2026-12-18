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
        count(*) filter (where u.dn_key is not null)                       as direct_user_members,
        count(*) filter (where ng.dn_key is not null)                      as nested_group_members,
        count(*) filter (where u.dn_key is null and ng.dn_key is null)     as unresolved_members
    from members m
    left join users u   on u.dn_key = m.member_dn_key
    left join groups ng on ng.dn_key = m.member_dn_key
    group by m.group_dn_key
),

effective as (
    select
        group_guid,
        count(*)                                  as effective_users,
        count(*) filter (where is_enabled)        as enabled_users,
        count(*) filter (where not is_enabled)    as disabled_users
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
    coalesce(d.direct_user_members, 0) + coalesce(d.nested_group_members, 0) = 0 as is_empty,
    g.group_name in ('Domain Admins', 'GG-IT-Admins')                        as is_privileged
from groups g
left join direct d     on d.group_dn_key = g.dn_key
left join effective e  on e.group_guid = g.group_guid
left join users owner  on owner.dn_key = g.managed_by_dn_key
