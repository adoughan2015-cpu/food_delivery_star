-- type 1: one row per menu item, all 214 of them.
-- the restaurant name is copied in, so "item 112" means something without another join.
with items as (
    select * from {{ ref('stg_menu_items') }}
),

restaurants as (
    select restaurant_id, restaurant_name from {{ ref('stg_restaurants') }}
)

select
    farm_fingerprint(cast(items.item_id as string)) as item_key,
    items.item_id,
    items.item_name,
    items.item_category,
    items.list_price,
    case
        when items.list_price < 10 then 'under 10'
        when items.list_price < 18 then '10 to 17.99'
        else '18 and up'
    end as price_band,
    restaurants.restaurant_name
from items
left join restaurants
    on items.restaurant_id = restaurants.restaurant_id