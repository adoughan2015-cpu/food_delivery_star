-- grain: one row per customer order (2,600 rows).
-- tip is recorded once per order but repeats on every line. summed per line it comes to
-- 11,233.00 against a true 5,831.50 (milestone 1, q&a 4), so it lives here and not on the lines.
with orders as (
    select * from {{ ref('int_orders') }}
),

line_counts as (
    select order_id, count(*) as line_count
    from {{ ref('int_order_lines') }}
    group by order_id
),

customers as (
    select customer_key, customer_id from {{ ref('dim_customer') }}
),

restaurants as (
    select restaurant_key, restaurant_id, effective_date, expiration_date
    from {{ ref('dim_restaurant') }}
),

drivers as (
    select driver_key, driver_id from {{ ref('dim_driver') }}
)

select
    orders.order_id,          -- degenerate dimension, and this table's primary key
    cast(format_date('%Y%m%d', date(orders.order_datetime)) as int64) as date_key,
    customers.customer_key,
    restaurants.restaurant_key,
    drivers.driver_key,
    orders.order_status,      -- degenerate dimension
    orders.payment_method,    -- degenerate dimension
    orders.tip as tip_amount, -- null = not recorded, 0 = no tip (milestone 2, q2)
    line_counts.line_count
from orders
left join line_counts
    on orders.order_id = line_counts.order_id
left join customers
    on orders.customer_id = customers.customer_id
left join restaurants
    on orders.restaurant_id = restaurants.restaurant_id
    and date(orders.order_datetime) >= restaurants.effective_date
    and date(orders.order_datetime) < restaurants.expiration_date
left join drivers
    on orders.driver_id = drivers.driver_id