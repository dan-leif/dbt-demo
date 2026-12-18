-- Every group each user is in, directly or through nested groups.
-- AD lets groups contain groups (e.g. user -> GG-Finance-Users -> GG-All-Staff ->
-- DL-Intranet-Read), so "who has access" needs a recursive walk up the chain.
-- The path check stops at loops (AD allows circular nesting), depth is capped at 10.
-- Paths are kept as text, which both DuckDB and SQL Server can build recursively.
{{ with_recursive() }}

edges as (
    select m.group_dn_key, m.member_dn_key, g.group_name
    from {{ ref('stg_ad_group_members') }} m
    join {{ ref('stg_ad_groups') }} g on g.dn_key = m.group_dn_key
),

users as (
    select dn_key from {{ ref('stg_ad_users') }}
),

walk (user_dn_key, group_dn_key, group_name, depth, path_dns, via_group_names) as (
    -- direct memberships of users
    select
        e.member_dn_key,
        e.group_dn_key,
        e.group_name,
        1,
        cast(concat('|', e.group_dn_key, '|') as varchar(4000)),   -- every group visited, for the loop check
        cast('' as varchar(4000))                                  -- groups in between (none yet)
    from edges e
    join users u on u.dn_key = e.member_dn_key

    union all

    -- one level up: groups that contain a group the user is already in
    select
        w.user_dn_key,
        e.group_dn_key,
        e.group_name,
        w.depth + 1,
        cast(concat(w.path_dns, e.group_dn_key, '|') as varchar(4000)),
        cast(concat(w.via_group_names, case when w.via_group_names = '' then '' else ' > ' end, w.group_name)
             as varchar(4000))
    from walk w
    join edges e on e.member_dn_key = w.group_dn_key
    where {{ dbt.position("concat('|', e.group_dn_key, '|')", 'w.path_dns') }} = 0
      and w.depth < 10
),

shortest as (
    select
        *,
        row_number() over (partition by user_dn_key, group_dn_key order by depth, via_group_names) as rn
    from walk
)

select
    user_dn_key,
    group_dn_key,
    depth                                   as nesting_depth,
    {{ as_bool('depth = 1') }}              as is_direct,
    -- the shortest chain of groups in between, e.g. 'GG-Finance-Users > GG-All-Staff'; '' when direct
    via_group_names
from shortest
where rn = 1
