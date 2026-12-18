{#
  Incremental model. The first run (or --full-refresh) builds the whole table.
  Later runs only take users whose whenChanged (changed_at) is newer than the
  newest one already here, and replace those rows (unique_key = user_guid).
  AD bumps whenChanged on any change, including logon-time updates, so a daily
  extract only reprocesses the accounts that actually changed.
#}
{{
    config(
        materialized='incremental',
        unique_key='user_guid',
        incremental_strategy='delete+insert',
        on_schema_change='append_new_columns'
    )
}}

with users as (
    select * from {{ ref('stg_ad_users') }}
),

changed as (
    select * from users
    {% if is_incremental() %}
    where changed_at > (
        select coalesce(max(changed_at), cast('1900-01-01' as {{ dbt.type_timestamp() }})) from {{ this }}
    )
    {% endif %}
)

select
    c.*,
    m.display_name   as manager_name,
    m.account_name   as manager_account_name,
    m.is_enabled     as manager_is_enabled
from changed c
left join users m on m.dn_key = c.manager_dn_key
