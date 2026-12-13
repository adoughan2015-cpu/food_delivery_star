
--Mmilestone 3: star schema ddl 
--
-- this file is my design written as ddl. dbt builds the real tables in fp_star with the same columns and types, so i run this in its own dataset, fp_star_ddl, where it can't clash with them. dimensions come first because the facts point to them.

-- bigquery doesn't enforce keys, so every key says "not enforced". the dbt tests do the real checking. bigquery also has no column defaults in this form, so dbt fills in the 1900-01-01, 9999-12-31 and 'Y' values when it loads dim_restaurant.
-- to run it again, I would meed to drop the dataset first: drop schema fp_star_ddl cascade;

create schema if not exists fp_star_ddl;

-- one row per day, 2024 and 2025. orders run from 2024-01-01 to 2025-02-04.
create table fp_star_ddl.dim_date (
    date_key      int64   not null,  -- surrogate key, yyyymmdd (20240315)
    full_date     date    not null,  -- natural key
    year          int64   not null,
    quarter       int64   not null,
    month_number  int64   not null,
    month_name    string  not null,
    day_name      string  not null,
    is_weekend    bool    not null,
    primary key (date_key) not enforced
);

-- type 1. one row per customer (200 rows).
create table fp_star_ddl.dim_customer (
    customer_key   int64   not null,  -- surrogate key
    customer_id    int64   not null,  -- natural key
    customer_name  string  not null,
    email          string,            -- missing for 20 customers
    phone          string,            -- missing for 41 customers
    zip            string  not null,  -- a label, so 02108 keeps its zero
    city           string  not null,
    state          string  not null,
    loyalty_tier   string  not null,
    signup_date    date    not null,
    primary key (customer_key) not enforced
);

-- type 1. one row per driver (30 rows).
create table fp_star_ddl.dim_driver (
    driver_key     int64   not null,  -- surrogate key
    driver_id      int64   not null,  -- natural key
    driver_name    string  not null,
    vehicle_type   string  not null,
    region         string  not null,
    hire_date      date    not null,
    driver_status  string  not null,  -- today's status, not the status on the order date
    primary key (driver_key) not enforced
);

-- type 1. one row per menu item, all 214, including item 51 that was never ordered.
create table fp_star_ddl.dim_menu_item (
    item_key         int64    not null,  -- surrogate key
    item_id          int64    not null,  -- natural key
    item_name        string   not null,
    item_category    string   not null,
    list_price       numeric  not null,
    price_band       string   not null,
    restaurant_name  string   not null,  -- copied in, so no extra join to dim_restaurant
    primary key (item_key) not enforced
);

-- type 2 on commission_rate, type 1 on the rest. one row per restaurant version
-- (42 rows until a rate changes).
create table fp_star_ddl.dim_restaurant (
    restaurant_key   int64    not null,  -- surrogate key, one per version
    restaurant_id    int64    not null,  -- natural key, repeats across versions
    restaurant_name  string   not null,
    cuisine          string   not null,
    zip              string   not null,
    city             string   not null,
    state            string   not null,
    is_active        bool     not null,
    commission_rate  numeric  not null,  -- the type 2 column
    effective_date   date     not null,  -- first day this version applies
    expiration_date  date     not null,  -- first day it stops applying, 9999-12-31 while current
    is_current       string   not null,  -- 'Y' or 'N'
    primary key (restaurant_key) not enforced
);

-- grain: one menu item on one customer order (4,988 rows).
create table fp_star_ddl.fct_order_lines (
    order_line_id      string   not null,  -- order_id-item_id
    date_key           int64    not null,
    customer_key       int64    not null,
    restaurant_key     int64    not null,
    item_key           int64    not null,
    driver_key         int64    not null,
    order_id           int64    not null,  -- degenerate dimension
    order_status       string   not null,  -- degenerate dimension
    payment_method     string   not null,  -- degenerate dimension
    quantity           int64,              -- null where the source said 99
    gross_amount       numeric,            -- quantity x price paid, null where quantity is null
    discount_amount    numeric,            -- null when nothing was recorded
    commission_amount  numeric,            -- gross_amount x the rate on the order date
    primary key (order_line_id) not enforced,
    foreign key (date_key) references fp_star_ddl.dim_date(date_key) not enforced,
    foreign key (customer_key) references fp_star_ddl.dim_customer(customer_key) not enforced,
    foreign key (restaurant_key) references fp_star_ddl.dim_restaurant(restaurant_key) not enforced,
    foreign key (item_key) references fp_star_ddl.dim_menu_item(item_key) not enforced,
    foreign key (driver_key) references fp_star_ddl.dim_driver(driver_key) not enforced
);

-- grain: one customer order (2,600 rows). tip is recorded once per order, so it lives here.
create table fp_star_ddl.fct_orders (
    order_id        int64    not null,  -- degenerate dimension and primary key
    date_key        int64    not null,
    customer_key    int64    not null,
    restaurant_key  int64    not null,
    driver_key      int64    not null,
    order_status    string   not null,  -- degenerate dimension
    payment_method  string   not null,  -- degenerate dimension
    tip_amount      numeric,            -- null = not recorded, 0 = no tip
    line_count      int64    not null,
    primary key (order_id) not enforced,
    foreign key (date_key) references fp_star_ddl.dim_date(date_key) not enforced,
    foreign key (customer_key) references fp_star_ddl.dim_customer(customer_key) not enforced,
    foreign key (restaurant_key) references fp_star_ddl.dim_restaurant(restaurant_key) not enforced,
    foreign key (driver_key) references fp_star_ddl.dim_driver(driver_key) not enforced
);
