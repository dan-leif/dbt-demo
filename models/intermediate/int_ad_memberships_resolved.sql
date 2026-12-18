-- Every group each user is in, directly or through nested groups.
-- AD lets groups contain groups (e.g. user -> GG-Finance-Users -> GG-All-Staff ->
-- DL-Intranet-Read), so "who has access" needs a recursive walk up the chain.
-- The path check stops at loops (AD allows circular nesting), depth is capped at 10.
with recursive

edges as (
    select m.group_dn_key, m.member_dn_key, g.group_name
    from {{ ref('stg_ad_group_members') }} m
    join {{ ref('stg_ad_groups') }} g on g.dn_key = m.group_dn_key
),

users as (
    select dn_key from {{ ref('stg_ad_users') }}
),

walk (user_dn_key, group_dn_key, depth, path_dns, path_names) as (
    -- direct memberships of users
    select e.member_dn_key, e.group_dn_key, 1, [e.group_dn_key], [e.group_name]
    from edges e
    join users u on u.dn_key = e.member_dn_key

    union all

    -- one level up: groups that contain a group the user is already in
    select w.user_dn_key, e.group_dn_key, w.depth + 1,
           list_append(w.path_dns, e.group_dn_key), list_append(w.path_names, e.group_name)
    from walk w
    join edges e on e.member_dn_key = w.group_dn_key
    where not list_contains(w.path_dns, e.group_dn_key)
      and w.depth < 10
)

select
    user_dn_key,
    group_dn_key,
    min(depth)                                      as nesting_depth,
    min(depth) = 1                                  as is_direct,
    -- the shortest chain, e.g. ['GG-Finance-Users', 'GG-All-Staff', 'DL-Intranet-Read']
    arg_min(path_names, depth)                      as path_group_names
from walk
group by user_dn_key, group_dn_key
