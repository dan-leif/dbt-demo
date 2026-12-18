-- Who has access to what: one row per user per group they are effectively in,
-- with how they got it (direct, or through which nested groups).
with access as (
    select * from {{ ref('int_ad_memberships_resolved') }}
),

users as (
    select * from {{ ref('int_ad_users_enriched') }}
),

groups as (
    select * from {{ ref('stg_ad_groups') }}
)

select
    u.user_guid,
    u.account_name,
    u.display_name,
    u.department,
    u.account_type,
    u.is_enabled,
    g.group_guid,
    g.group_name,
    g.group_scope,
    g.group_category,
    case when a.is_direct then 'direct' else 'nested' end         as access_type,
    a.nesting_depth,
    case when a.is_direct then null
         else array_to_string(a.path_group_names[1:-2], ' > ')
    end                                                             as granted_via
from access a
join users u  on u.dn_key = a.user_dn_key
join groups g on g.dn_key = a.group_dn_key
