-- type 1: one row per customer, current values only (200 rows).
-- zip, city and state sit here instead of in a zip table. in milestone 2, comparison
-- question 3, that zip table cost me a fifth join.
select
    farm_fingerprint(cast(customer_id as string)) as customer_key,
    customer_id,
    customer_name,
    email,
    phone,
    zip,
    city,
    state,
    loyalty_tier,
    signup_date
from {{ ref('stg_customers') }}