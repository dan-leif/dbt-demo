-- Starter queries for the AD demo in SQL Server (database ad_demo).
-- Select one query and press F5 (or Execute) to run just that one.

-- 1. Which accounts are risky, and why?
select account_name, display_name, department, risk_count, risk_reasons
from ad_demo.marts.mart_account_health
where risk_count > 0
order by risk_count desc, account_name;

-- 2. Who has access to the intranet, and how did they get it?
select account_name, display_name, access_type, granted_via
from ad_demo.marts.mart_user_access
where group_name = 'DL-Intranet-Read'
order by access_type, account_name;

-- 3. Which groups need cleanup?
select group_name, owner_name, effective_users, disabled_users, unresolved_members, is_empty
from ad_demo.marts.mart_group_summary
order by is_empty desc, disabled_users desc;

-- 4. Before and after: the raw AD row next to the cleaned one, for one account.
select sAMAccountName, userAccountControl, lastLogonTimestamp, department
from ad_demo.bronze.raw_ad_users
where sAMAccountName = 'alowe';

select account_name, is_enabled, last_logon_at, department
from ad_demo.staging.stg_ad_users
where account_name = 'alowe';
