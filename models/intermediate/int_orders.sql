-- one row per order (2,600 rows).
-- every order-level column is the same on all lines of an order (tip is tested on
-- stg_orders, and the 2,600 rows of orders_3nf in milestone 2 showed the rest),
-- so distinct folds 5,011 lines into 2,600 orders.
select distinct
    order_id,
    order_datetime,
    customer_id,
    restaurant_id,
    driver_id,
    payment_method,
    order_status,
    tip
from {{ ref('stg_orders') }}