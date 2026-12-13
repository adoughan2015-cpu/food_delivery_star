select restaurant_key, restaurant_id, restaurant_name, commission_rate,
       effective_date, expiration_date, is_current
from fp_star.dim_restaurant
where restaurant_id = 28;

select restaurant_id, commission_rate, dbt_valid_from, dbt_valid_to
from fp_star.snap_restaurants
where restaurant_id = 28;



-- q1. which cuisines bring in most of our delivered revenue, and how many of them does it take to pass 80%?
-- no partition, because each share is a share of the whole platform.
-- the running total uses a rows frame with cuisine as a tie-break, so each
-- cuisine is added once, in a fixed order.

with cuisine_revenue as (
    select
        r.cuisine,
        sum(f.gross_amount) as revenue  -- null on the 99 lines, so sum() skips them
    from fp_star.fct_order_lines as f
    join fp_star.dim_restaurant as r
        on f.restaurant_key = r.restaurant_key
    where f.order_status = 'delivered'
    group by r.cuisine
)

select
    rank() over (order by revenue desc) as revenue_rank,
    cuisine,
    round(revenue, 2) as revenue,
    round(100 * revenue / sum(revenue) over (), 1) as share_pct,
    round(
        100 * sum(revenue) over (
            order by revenue desc, cuisine
            rows between unbounded preceding and current row
        ) / sum(revenue) over (),
        1
    ) as running_share_pct
from cuisine_revenue
order by revenue_rank;


-- Q2. when did the restaurants we lost take their last order, and did they leave one at a time or in a wave? 
---is_active is false for exactly these 11 (milestone 2, q6). lag has no partition because the question is about one timeline for the whole platform.

with last_orders as (
    select
        r.restaurant_name,
        r.city,
        count(*) as orders_received,
        max(d.full_date) as last_order_date
    from fp_star.fct_orders as f
    join fp_star.dim_restaurant as r
        on f.restaurant_key = r.restaurant_key
    join fp_star.dim_date as d
        on f.date_key = d.date_key
    where r.is_active = false
    group by r.restaurant_name, r.city
)

select
    restaurant_name,
    city,
    orders_received,
    last_order_date,
    date_diff(
        last_order_date,
        lag(last_order_date) over (order by last_order_date, restaurant_name),
        day
    ) as days_since_previous_closure
from last_orders
order by last_order_date, restaurant_name;



-- Q3. when a restaurant's commission rate changes, what did its past orders earn,  and what would they have earned if i had simply overwritten the rate? 
-- partition by restaurant_id, so a rate is only compared with its own restaurant's next rate. lead brings the new rate onto the old version's row.

    with versions as (
        select
            restaurant_key,
            restaurant_name,
            commission_rate,
            effective_date,
            expiration_date,
            lead(commission_rate) over (
                partition by restaurant_id
                order by effective_date
            ) as next_rate,
            count(*) over (partition by restaurant_id) as version_count
        from fp_star.dim_restaurant
    ),

    delivered as (
        select
            restaurant_key,
            count(distinct order_id) as delivered_orders,
            sum(gross_amount) as revenue,
            sum(commission_amount) as commission_earned
        from fp_star.fct_order_lines
        where order_status = 'delivered'
        group by restaurant_key
    )

    select
        v.restaurant_name,
        v.effective_date,
        v.expiration_date,
        v.commission_rate,
        v.next_rate,
        d.delivered_orders,
        round(d.revenue, 2) as revenue,
        round(d.commission_earned, 2) as commission_earned,
        round(d.revenue * v.next_rate, 2) as commission_if_overwritten
    from versions as v
    left join delivered as d
        on v.restaurant_key = d.restaurant_key
    where v.version_count > 1
    order by v.restaurant_name, v.effective_date;


