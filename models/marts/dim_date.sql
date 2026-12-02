-- one row per day for 2024 and 2025. orders run from 2024-01-01 to 2025-02-04.
select
    cast(format_date('%Y%m%d', calendar_date) as int64) as date_key,
    calendar_date as full_date,
    extract(year from calendar_date) as year,
    extract(quarter from calendar_date) as quarter,
    extract(month from calendar_date) as month_number,
    format_date('%B', calendar_date) as month_name,
    format_date('%A', calendar_date) as day_name,
    extract(dayofweek from calendar_date) in (1, 7) as is_weekend
from unnest(generate_date_array('2024-01-01', '2025-12-31')) as calendar_date