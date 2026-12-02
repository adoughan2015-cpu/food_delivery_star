-- one row per order line, as stored in fp_orders (5,011 rows).
-- cleaning only: status and payment lowercased, money cast to numeric.
-- the customer, restaurant and item text copied onto each line is left out on purpose.
-- the dimensions read the master tables instead. that keeps the round rock line and
-- the 15 item_category spellings out of the star.
-- the 99 placeholder and the 23 repeated pairs are business rules, so they wait
-- for int_order_lines.
select
    order_id,
    order_datetime,
    customer_id,
    restaurant_id,
    driver_id,
    item_id,
    quantity,
    cast(unit_price as numeric) as unit_price,
    cast(line_total as numeric) as line_total,
    cast(discount as numeric) as discount,
    cast(tip as numeric) as tip,
    lower(payment_method) as payment_method,
    lower(order_status) as order_status
from {{ source('final_project', 'fp_orders') }}