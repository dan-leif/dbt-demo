{#
  Doc blocks: column descriptions written once and reused in several YAML files with
  description: '{{ doc("block_name") }}'. The user columns appear in stg_ad_users and
  again in int_ad_users_enriched, so each is described here only once.
#}

{% docs user_guid %}The account's permanent unique id (AD objectGUID, lower case). The key for user accounts.{% enddocs %}

{% docs user_sid %}Security identifier (objectSid), the id Windows uses in permissions.{% enddocs %}

{% docs account_name %}Login name (sAMAccountName), lower case, e.g. `alowe`.{% enddocs %}

{% docs user_principal_name %}Email-style login (userPrincipalName), lower case.{% enddocs %}

{% docs user_dn_key %}The account's distinguished name made comparable: trimmed, no spaces after commas, lower case (macro `normalize_dn`). Used to join memberships and managers.{% enddocs %}

{% docs user_distinguished_name %}The account's distinguished name exactly as AD gave it.{% enddocs %}

{% docs display_name %}Display name. For service accounts, what the account is for.{% enddocs %}

{% docs first_name %}First name (givenName). Null for service accounts.{% enddocs %}

{% docs last_name %}Last name (sn). Null for service accounts.{% enddocs %}

{% docs user_email %}Email address, lower case. Null when blank in AD.{% enddocs %}

{% docs employee_id %}HR employee number. Null for contractors and service accounts.{% enddocs %}

{% docs job_title %}Job title from AD.{% enddocs %}

{% docs department %}Department with spelling variants merged (FIN, finance → Finance; I.T. → IT ...). Null when blank in AD.{% enddocs %}

{% docs office %}Office or site.{% enddocs %}

{% docs manager_dn_key %}The manager's normalised distinguished name. Null when no manager is set.{% enddocs %}

{% docs account_type %}`service` when the login name starts with `svc_`, otherwise `person`.{% enddocs %}

{% docs user_account_control %}The raw userAccountControl number, kept for reference. The flags in it are decoded into the is_/password_ columns.{% enddocs %}

{% docs is_enabled %}True when the account can sign in: the ACCOUNTDISABLE flag (2) is not set in userAccountControl.{% enddocs %}

{% docs password_never_expires %}True when flag 65536 (DONT_EXPIRE_PASSWORD) is set: the password never has to be changed.{% enddocs %}

{% docs password_not_required %}True when flag 32 (PASSWD_NOTREQD) is set: the account may have an empty password.{% enddocs %}

{% docs user_created_at %}When the account was created (whenCreated).{% enddocs %}

{% docs user_changed_at %}When anything on the account last changed (whenChanged). The incremental model uses it to pick up only changed accounts.{% enddocs %}

{% docs last_logon_at %}Approximate last logon (lastLogonTimestamp turned from a Windows FILETIME into a timestamp by `filetime_to_timestamp`). Null if never logged on.{% enddocs %}

{% docs password_last_set_at %}When the password was last changed (pwdLastSet as a timestamp).{% enddocs %}

{% docs account_expires_at %}When the account stops working (accountExpires as a timestamp). Null means it never expires.{% enddocs %}

{% docs loaded_at %}When the extract ran (_loaded_at). Account-health ages are measured from this, not from today.{% enddocs %}

{% docs group_dn_key %}The group's distinguished name made comparable (macro `normalize_dn`).{% enddocs %}
