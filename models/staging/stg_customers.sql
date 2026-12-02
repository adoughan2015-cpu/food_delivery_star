-- one row per customer, from the master list (200 rows)
select
    customer_id,
    concat(first_name, ' ', last_name) as customer_name,
    email,
    phone,
    cast(zip as string) as zip,  -- a label, not a number. keeps boston's leading zero (02108)
    city,
    state,
    loyalty_tier,
    signup_date
from {{ source('final_project', 'fp_customers') }}