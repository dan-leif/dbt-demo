-- Warns about memberships whose member DN matches no user and no group in the extract,
-- e.g. accounts deleted between the group and user extracts. severity = warn: dbt reports
-- them without stopping the build.
{{ config(severity='warn') }}

select m.group_dn_key, m.member_dn_key
from {{ ref('stg_ad_group_members') }} m
left join {{ ref('stg_ad_users') }} u  on u.dn_key = m.member_dn_key
left join {{ ref('stg_ad_groups') }} g on g.dn_key = m.member_dn_key
where u.dn_key is null and g.dn_key is null
