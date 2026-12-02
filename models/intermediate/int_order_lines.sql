-- one row per item on an order (4,988 rows). two rules from milestone 2:
-- 1. a quantity of 99 is a placeholder, so it becomes null. sum() then skips it.
--    (milestone 2, q1: those lines turn august 2024 from 8,041.44 into 21,829.17.)
-- 2. the 23 repeated order/item pairs are added into one line. 20 of them disagree,
--    so keeping one row and dropping the other would be a guess.
-- unit_price is the price actually paid, so a later menu price change can't rewrite it.
select
    order_id,
    item_id,
    sum(nullif(quantity, 99)) as quantity,
    sum(nullif(quantity, 99)) * any_value(unit_price) as gross_amount,
    sum(discount) as discount_amount
from {{ ref('stg_orders') }}
group by order_id, item_id