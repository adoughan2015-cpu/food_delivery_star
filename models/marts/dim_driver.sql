-- type 1: one row per driver (30 rows).
-- driver_status is today's status (milestone 2, q7). when a driver stopped working
-- is already visible in the fact tables through their last order date.
select
    farm_fingerprint(cast(driver_id as string)) as driver_key,
    driver_id,
    driver_name,
    vehicle_type,
    region,
    hire_date,
    driver_status
from {{ ref('stg_drivers') }}