{% docs __overview__ %}
# Active Directory analytics with dbt

A demo that turns a raw, **fake** Active Directory extract (users, groups, group
memberships) into tables that answer: **who has access to what**, **which accounts are
risky**, and **which groups need cleanup**.

**Layers:** `seeds` (bronze, the extract as-is) → `staging` (clean) → `intermediate`
(connect: managers, nested groups) → `marts` (answer).

- **Lineage graph (tables):** the round button at the bottom right of this page.
- **Column lineage (where each column comes from):** [open the column lineage page](https://dan-leif.github.io/dbt-demo/lineage/),
  made with the open-source tool dbt-colibri.
- **Code and README:** [github.com/dan-leif/dbt-demo](https://github.com/dan-leif/dbt-demo)
{% enddocs %}
