-- Warns when a disabled account still has admin rights (directly or through nesting).
{{ config(severity='warn') }}

select account_name, display_name, group_name, access_type
from {{ ref('mart_user_access') }}
where is_enabled = 0
  and group_name in ('Domain Admins', 'GG-IT-Admins')
