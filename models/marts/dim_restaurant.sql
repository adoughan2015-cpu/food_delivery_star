-- type 2 on commission_rate, type 1 on everything else.
-- snap_restaurants keeps every commission_rate a restaurant has had.
-- the type 1 columns come from today's staging row, so a correction (like restaurant 41's
-- trailing space) reaches every version. they can't come from the snapshot, because a
-- snapshot never updates the columns it doesn't check.
with versions as (
    select
        dbt_scd_id,
        restaurant_id,
        cast(commission_rate as numeric) as commission_rate,
        dbt_valid_from,
        dbt_valid_to,
        row_number() over (partition by restaurant_id order by dbt_valid_from) as version_number
    from {{ ref('snap_restaurants') }}
),

current_values as (
    select * from {{ ref('stg_restaurants') }}
)

select
    farm_fingerprint(versions.dbt_scd_id) as restaurant_key,
    versions.restaurant_id,
    current_values.restaurant_name,
    current_values.cuisine,
    current_values.zip,
    current_values.city,
    current_values.state,
    current_values.is_active,
    versions.commission_rate,
    -- the first snapshot ran long after these orders were placed. if version 1 started on
    -- the snapshot date, no order in fp_orders would find a restaurant row.
    if(versions.version_number = 1, date '1900-01-01', date(versions.dbt_valid_from)) as effective_date,
    coalesce(date(versions.dbt_valid_to), date '9999-12-31') as expiration_date,
    if(versions.dbt_valid_to is null, 'Y', 'N') as is_current
from versions
left join current_values
    on versions.restaurant_id = current_values.restaurant_id