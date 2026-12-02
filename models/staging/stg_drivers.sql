-- one row per driver (30 rows)
select
    driver_id,
    driver_name,
    vehicle_type,
    region,
    hire_date,
    status as driver_status
from {{ source('final_project', 'fp_drivers') }}