-- grain: one row per menu item on one customer order (4,988 rows).
-- left joins on purpose. a missing dimension row shows up as a null key and fails a test,
-- instead of quietly dropping the line.
with lines as (
    select * from {{ ref('int_order_lines') }}
),

orders as (
    select * from {{ ref('int_orders') }}
),

customers as (
    select customer_key, customer_id from {{ ref('dim_customer') }}
),

restaurants as (
    select restaurant_key, restaurant_id, commission_rate, effective_date, expiration_date
    from {{ ref('dim_restaurant') }}
),

items as (
    select item_key, item_id from {{ ref('dim_menu_item') }}
),

drivers as (
    select driver_key, driver_id from {{ ref('dim_driver') }}
)

select
    concat(cast(lines.order_id as string), '-', cast(lines.item_id as string)) as order_line_id,
    cast(format_date('%Y%m%d', date(orders.order_datetime)) as int64) as date_key,
    customers.customer_key,
    restaurants.restaurant_key,
    items.item_key,
    drivers.driver_key,
    lines.order_id,           -- degenerate dimension
    orders.order_status,      -- degenerate dimension
    orders.payment_method,    -- degenerate dimension
    lines.quantity,
    lines.gross_amount,
    lines.discount_amount,
    -- the rate here is the one in force on the order date, picked by the restaurant join below
    lines.gross_amount * restaurants.commission_rate as commission_amount
from lines
left join orders
    on lines.order_id = orders.order_id
left join customers
    on orders.customer_id = customers.customer_id
left join restaurants
    on orders.restaurant_id = restaurants.restaurant_id
    and date(orders.order_datetime) >= restaurants.effective_date
    and date(orders.order_datetime) < restaurants.expiration_date
left join items
    on lines.item_id = items.item_id
left join drivers
    on orders.driver_id = drivers.driver_id