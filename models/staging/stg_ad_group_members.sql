-- One row per direct membership (group contains member). The member can be a
-- user or another group. DNs are normalised so they match the users and groups
-- tables whatever their case or spacing; exact duplicates after that are dropped.
select distinct
    {{ normalize_dn('group_distinguishedName') }}   as group_dn_key,
    {{ normalize_dn('member_distinguishedName') }}  as member_dn_key,
    _loaded_at                                      as loaded_at
from {{ ref('raw_ad_group_members') }}
