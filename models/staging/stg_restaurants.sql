-- one row per restaurant (42 rows)
select
    restaurant_id,
    trim(restaurant_name) as restaurant_name,  -- restaurant 41 ends in a space
    lower(cuisine) as cuisine,                 -- restaurant 42 is written 'sushi'
    zip,
    city,
    state,
    cast(commission_rate as numeric) as commission_rate,
    is_active = 1 as is_active                 -- 1/0 becomes true/false
from {{ source('final_project', 'fp_restaurants') }}