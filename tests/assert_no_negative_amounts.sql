-- Singular test: fails if any order has a negative total.
select * from {{ ref('orders') }} where amount < 0
