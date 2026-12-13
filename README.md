# food_delivery_star

I built this for my ALY6600 final project. It takes the five raw tables of a food delivery platform, cleans them once with dbt, and builds a star schema in BigQuery with two fact tables and five dimensions. A three-page Power BI report reads that star and nothing else.

- **Warehouse:** Google BigQuery. Raw tables in `final_project`, the star in `fp_star`.
- **Pipeline:** dbt. One snapshot, 14 models, 16 tests, one exposure for the dashboard.
- **Dashboard:** Power BI Desktop, Import mode. File in `dashboard/`.
- **Also here:** my design written as DDL (`ddl/star_schema_ddl.sql`, runs in `fp_star_ddl`) and my Milestone 3 window queries (`analyses/analytical_queries.sql`).

**Sections:** [Why this exists](#why-this-exists) · [The data](#the-data) · [The star schema](#the-star-schema) · [SCD decisions](#scd-decisions) · [The dbt pipeline](#the-dbt-pipeline) · [How I test it](#how-i-test-it) · [The dashboard](#the-dashboard) · [Assumptions and limitations](#assumptions-and-limitations) · [Run it yourself](#run-it-yourself) · [What's in the repo](#whats-in-the-repo)

## Why this exists

The platform records every order at checkout as one row per item in `fp_orders`, and copies the customer, restaurant, tip and status onto every row. When I profiled it in Milestone 1, and dug further in Milestone 2, four things stood out:

- the tip is given once per order but sits on every line, so adding it up per line gives 11,233.00 instead of the real 5,831.50
- 62 lines have a quantity of 99, which looks like a placeholder, not an order
- `order_status` is spelled five ways, so a filter on `'Delivered'` caught only 1,190 of 4,427 delivered rows
- 23 order/item pairs appear twice, and 20 of them disagree with each other

In Milestone 2 I had to remember `lower()`, the quantity filter and the one-row-per-order trick in every single query. One slip and August 2024 showed 21,829.17 of revenue instead of 8,041.44. The point of this project is that those rules now run once, in dbt, and nobody has to remember them again.

The report on top answers three questions:

1. Which cuisines bring in our delivered revenue, and does any one dominate?
2. When did we lose restaurants, and did monthly revenue drop?
3. Where are orders cancelled most often?

The milestones build on each other: profiling and 3NF in M1, analytical SQL and a schema comparison in M2, the star schema and dbt in M3, and the dashboard and this README in M4.

## The data

Five raw tables in `final_project`, covering orders from 2024-01-01 to 2025-02-04.

| table | rows | one row is | goes to |
|---|---|---|---|
| `fp_orders` | 5,011 | one item on one order | `fct_order_lines` and `fct_orders` |
| `fp_customers` | 200 | a customer | `dim_customer` |
| `fp_restaurants` | 42 | a restaurant | `dim_restaurant`, through `snap_restaurants` |
| `fp_menu_items` | 214 | a menu item | `dim_menu_item` |
| `fp_drivers` | 30 | a driver | `dim_driver` |

The dimensions load from the four master tables, not from the copies inside `fp_orders`. That's why restaurants 41 and 42 and item 51 exist in the star even though nobody ordered them, and why the one Round Rock line (customer 5 typed into the wrong city) can't get in.

## The star schema

**Two grains, two facts.**

- `fct_order_lines`: one menu item on one customer order (4,988 rows)
- `fct_orders`: one customer order (2,600 rows)

Every measure belongs to the item line except the tip, which belongs to the order. I gave the tip its own fact instead of splitting it across lines, because a split would invent a tip per item that nobody recorded. Both facts share the same dimensions, so one slicer filters both.

```mermaid
erDiagram
    dim_date ||--o{ fct_order_lines : "date_key"
    dim_customer ||--o{ fct_order_lines : "customer_key"
    dim_restaurant ||--o{ fct_order_lines : "restaurant_key"
    dim_menu_item ||--o{ fct_order_lines : "item_key"
    dim_driver ||--o{ fct_order_lines : "driver_key"
    dim_date ||--o{ fct_orders : "date_key"
    dim_customer ||--o{ fct_orders : "customer_key"
    dim_restaurant ||--o{ fct_orders : "restaurant_key"
    dim_driver ||--o{ fct_orders : "driver_key"

    fct_order_lines {
        string order_line_id PK
        int date_key FK
        int customer_key FK
        int restaurant_key FK
        int item_key FK
        int driver_key FK
        int order_id "degenerate"
        string order_status "degenerate"
        string payment_method "degenerate"
        int quantity
        numeric gross_amount
        numeric discount_amount
        numeric commission_amount
    }
    fct_orders {
        int order_id PK
        int date_key FK
        int customer_key FK
        int restaurant_key FK
        int driver_key FK
        string order_status "degenerate"
        string payment_method "degenerate"
        numeric tip_amount
        int line_count
    }
    dim_customer {
        int customer_key PK
        int customer_id
        string customer_name
        string email
        string phone
        string zip
        string city
        string state
        string loyalty_tier
        date signup_date
    }
    dim_restaurant {
        int restaurant_key PK
        int restaurant_id
        string restaurant_name
        string cuisine
        string zip
        string city
        string state
        bool is_active
        numeric commission_rate "Type 2"
        date effective_date
        date expiration_date
        string is_current
    }
    dim_menu_item {
        int item_key PK
        int item_id
        string item_name
        string item_category
        numeric list_price
        string price_band
        string restaurant_name
    }
    dim_driver {
        int driver_key PK
        int driver_id
        string driver_name
        string vehicle_type
        string region
        date hire_date
        string driver_status
    }
    dim_date {
        int date_key PK
        date full_date
        int year
        int quarter
        int month_number
        string month_name
        string day_name
        bool is_weekend
    }
```

**The measures and how they add up**

| measure | fact | adds up? | note |
|---|---|---|---|
| `quantity` | lines | yes | NULL on the 61 placeholder lines, so `sum()` skips them |
| `gross_amount` | lines | yes | quantity × the price actually paid. This is revenue. |
| `discount_amount` | lines | yes, if it's dollars | the source never says dollars or percent |
| `commission_amount` | lines | yes | gross_amount × the rate in force on the order date |
| `tip_amount` | orders | yes, at the order grain | never add it after a join to the lines, or it repeats again |
| `line_count` | orders | yes | lines per order. `sum()` over orders gives basket size. |

**Keys.** Dimension keys are `farm_fingerprint()` hashes of the natural key (or of the snapshot row id for restaurant versions), so a rebuild always gives the same keys. `date_key` is the date as `yyyymmdd`.

**One thing to remember when querying:** revenue and commission questions filter on `order_status = 'delivered'`. Cancelled orders keep their amounts on purpose, so the value lost to cancellations (11,989.04) can be measured.

## SCD decisions

Only one attribute keeps history: `commission_rate` on `dim_restaurant`.

| dimension | Type 2 | Type 1 | Type 0 | why |
|---|---|---|---|---|
| `dim_restaurant` | `commission_rate` | name, cuisine, zip, city, state, `is_active` | `restaurant_id` | commission is money already reported. Each order must keep the rate it was charged. |
| `dim_customer` | none | name, email, phone, zip, city, state, `loyalty_tier` | `customer_id`, `signup_date` | the restaurant on each order already records where it happened, and no question so far needs the tier someone had back then |
| `dim_menu_item` | none | name, category, `list_price`, `price_band`, restaurant name | `item_id` | the price actually paid is already on the fact |
| `dim_driver` | none | name, `vehicle_type`, `region`, `driver_status` | `driver_id`, `hire_date` | status is today's value, and the last order date in the facts shows when a driver stopped |
| `dim_date` | none | none | all | the calendar never changes |

`snap_restaurants` uses the `check` strategy on `commission_rate`, because `fp_restaurants` has no `updated_at` column. `dim_restaurant` turns each snapshot row into a version with `effective_date`, `expiration_date` and `is_current` (`'Y'` or `'N'`). A version runs from its effective date up to the day before its expiration date, and the current one ends on 9999-12-31. Both facts pick the version by order date.

The hardest call was where version 1 starts. The snapshot first ran in 2026, after every order, so a version starting that day would match nothing. I backdated version 1 to 1900-01-01. That claims today's rates are the rates those orders paid, which the data can't prove. I wrote the same note into `dim_restaurant.sql`.

**I tested it.** I moved Smoke Stack #3 (restaurant 28) from 20% to 15% in the source and ran `dbt snapshot` and `dbt run` again. The 20% row closed on 2026-12-02 and a 15% row opened with a new key. All 169 delivered orders still point to the 20% version, so the 1,432.72 already earned stayed put. A plain overwrite would have turned it into 1,074.54 without any error. Then it got a second test I didn't plan. My raw tables vanished in December (see the limits below), and the fresh copy from `data/` has Smoke Stack #3 on 20% again. The snapshot closed the 15% row and opened a third version, so my `dim_restaurant` has 44 rows: 42 restaurants plus two extra versions of Smoke Stack #3. The 169 orders still point to the first 20% row.

## The dbt pipeline

Run order. The snapshot goes first because `dim_restaurant` reads it:

```bash
dbt snapshot
dbt run
dbt test
```

| layer | models | built as | what it does |
|---|---|---|---|
| snapshot | `snap_restaurants` | snapshot table | keeps every commission rate a restaurant has had |
| staging | `stg_customers`, `stg_drivers`, `stg_menu_items`, `stg_orders`, `stg_restaurants` | views | one per source table. Rename, cast money to numeric, trim names, lowercase status, payment and cuisine. Nothing is removed. |
| intermediate | `int_order_lines`, `int_orders` | views | the business rules: 99 becomes NULL, the 23 repeated pairs are added into one line, and 5,011 lines fold into 2,600 orders |
| marts | `dim_customer`, `dim_date`, `dim_driver`, `dim_menu_item`, `dim_restaurant`, `fct_order_lines`, `fct_orders` | tables | keys and joins only |

The DAG, written as "what each model is built from":

| model | built from |
|---|---|
| `snap_restaurants` | `fp_restaurants` |
| each `stg_` model | its own table in `final_project` |
| `int_order_lines`, `int_orders` | `stg_orders` |
| `dim_customer` | `stg_customers` |
| `dim_driver` | `stg_drivers` |
| `dim_menu_item` | `stg_menu_items`, `stg_restaurants` |
| `dim_restaurant` | `snap_restaurants`, `stg_restaurants` |
| `dim_date` | nothing, it's a generated calendar |
| `fct_order_lines` | `int_order_lines`, `int_orders`, `dim_customer`, `dim_restaurant`, `dim_menu_item`, `dim_driver` |
| `fct_orders` | `int_orders`, `int_order_lines`, `dim_customer`, `dim_restaurant`, `dim_driver` |
| exposure `food_delivery_star_dashboard` | all seven marts |

The dashboard is declared as a dbt exposure in `models/marts/exposures.yml`, so it shows up at the end of the lineage graph in `dbt docs` and I can see which models it depends on before I change one.

![dbt lineage graph with the exposure](docs/lineage.png)

## How I test it

I put the 16 tests where this data has already broken, or where my own rules could break:

- **the casing problem:** `accepted_values` on `stg_orders.order_status`
- **the repeated tip:** custom `one_value_per_order` on `stg_orders.tip`, plus `unique` and `not_null` on `fct_orders.order_id`
- **the repeated pairs:** `unique` and `not_null` on `fct_order_lines.order_line_id`
- **the Type 2 history:** `unique` on `dim_restaurant.restaurant_key`, `unique` on `restaurant_id` where `is_current = 'Y'`, `accepted_values` on `is_current`, `not_null` and `relationships` on `fct_order_lines.restaurant_key`, and `unique` and `not_null` on the source `restaurant_id` the snapshot reads
- **the joins:** `unique` on `dim_customer.customer_key`, and `relationships` from `fct_order_lines.date_key` to `dim_date`
- **revenue as a whole:** custom `reconciles_with_stg_orders`, which fails if the total of `gross_amount` drifts from the source total for real lines. A fan-out pushes it up and a lost line pulls it down.

Each test has its reason written beside it in `staging.yml` and `marts.yml`. The two custom tests are in `tests/generic/`.

For the dashboard itself, I checked every number against SQL on `fp_star` before I trusted it. For example, the four KPI cards:

```sql
select
    round(sum(if(order_status = 'delivered', gross_amount, 0)), 2) as delivered_revenue,     -- 87,598.97
    round(sum(if(order_status = 'delivered', commission_amount, 0)), 2) as commission,       -- 13,768.85
    round(sum(if(order_status = 'cancelled', gross_amount, 0)), 2) as lost_to_cancellations  -- 11,989.04
from fp_star.fct_order_lines;

select countif(order_status = 'delivered') as delivered_orders  -- 2,303
from fp_star.fct_orders;
```

![dbt test, PASS=16](docs/dbt_test.png)

## The dashboard

**File:** `dashboard/food_delivery_star.pbix`, plus a PDF export.

**Connection:** Power BI Desktop's Google BigQuery connector in **Import** mode. It loads the seven tables of `fp_star` and nothing from `final_project`. Import keeps a copy of the data inside the file, so anyone can open it without access to my BigQuery project, and the star only changes when I run dbt anyway.

**Model:** nine many-to-one relationships, single direction, from the dimensions to the facts. `dim_date`, `dim_customer`, `dim_restaurant` and `dim_driver` each connect to both facts. `dim_menu_item` connects only to `fct_order_lines`, because a whole order has no single item.

![power bi model view](docs/model_view.png)

**Measures (DAX)**

```dax
delivered revenue = CALCULATE ( SUM ( fct_order_lines[gross_amount] ), fct_order_lines[order_status] = "delivered" )
commission earned = CALCULATE ( SUM ( fct_order_lines[commission_amount] ), fct_order_lines[order_status] = "delivered" )
lost to cancellations = CALCULATE ( SUM ( fct_order_lines[gross_amount] ), fct_order_lines[order_status] = "cancelled" )
orders = COUNTROWS ( fct_orders )
delivered orders = CALCULATE ( [orders], fct_orders[order_status] = "delivered" )
cancelled orders = CALCULATE ( [orders], fct_orders[order_status] = "cancelled" )
cancellation rate = DIVIDE ( [cancelled orders], [orders] )
revenue share = DIVIDE ( [delivered revenue], CALCULATE ( [delivered revenue], REMOVEFILTERS ( dim_restaurant[cuisine] ) ) )
last order date = CALCULATE ( MAX ( dim_date[full_date] ), CROSSFILTER ( fct_orders[date_key], dim_date[date_key], BOTH ) )
```

Plus one calculated column on `dim_date` for the monthly axis:

```dax
year month = dim_date[year] & "-" & FORMAT ( dim_date[month_number], "00" )
```

**The three pages**

| page | question | visuals | what it shows (all years, all tiers) |
|---|---|---|---|
| 1 · Revenue | Which cuisines bring in our delivered revenue, and does any one dominate? | 4 KPI cards and a bar chart of `revenue share` by cuisine | vegan leads, but with only 16.0%. It takes 8 of the 10 cuisines to pass 80%, so there is no 80/20 split. Burgers is smallest at 5.6%. |
| 2 · Restaurants | When did we lose restaurants, and did monthly revenue drop? | line chart of `delivered revenue` by `year month`, and a table of restaurants with `is_active = false` | five small restaurants left between 10 and 30 May 2024. Revenue still stayed between 5,720 and 8,041 in every full month. Denver lost 3 of its 5 restaurants. |
| 3 · Cancellations | Where are orders cancelled most often? | bar chart of `cancellation rate` by customer state, and two cards | Colorado cancels 15.4% of orders, twice Massachusetts (7.7%). The platform rate is 11.4% (297 of 2,600). |

**Filters:** two slicers on dimension attributes, synced across all three pages: `dim_date[year]` and `dim_customer[loyalty_tier]`. Because both facts share these dimensions, one click filters revenue, orders and cancellations together.

**The story for a stakeholder:** our revenue isn't hanging on one cuisine, and losing eleven restaurants in 2024 didn't dent monthly revenue. The place that needs attention is Denver. It lost three of its five restaurants, and Colorado customers cancel more than anyone else.

**To refresh:** run dbt, then open the file and click **Home > Refresh**.

![page 1, revenue](dashboard/page1_revenue.png)

![page 2, restaurants](dashboard/page2_restaurants.png)

![page 3, cancellations](dashboard/page3_cancellations.png)

## Assumptions and limitations

I'd rather list these than have someone find them later.

- **I add the 23 repeated pairs together.** Twenty of them disagree, and dropping one row would be a guess. If they turn out to be double entries, revenue is overstated: keeping only the lower row of each pair gives 87,164.99 instead of 87,598.97.
- **99 is a placeholder.** The 61 lines that only had 99 keep their place in the fact with a NULL quantity and NULL revenue.
- **A NULL tip means "not recorded".** 538 delivered orders have a real 0, so "no tip" is stored as 0 and a blank is most likely missing.
- **Discount is treated as dollars.** If it's really a percent, `discount_amount` can't be added up.
- **Today's rates are assumed for 2024.** Version 1 of every restaurant is backdated to 1900-01-01. If a restaurant paid a different rate in early 2024, its commission is wrong and no test will notice.
- **The tier slicer shows today's tier.** `dim_customer` is Type 1, so an order from someone who was upgraded counts under their new tier.
- **51 orders are dated before their driver's hire date.** They're still in the facts (Milestone 2, Q8). The next test I'd add is a warning-level one that counts them.
- **Restaurants 41 and 42 are in `dim_restaurant` but have no orders,** so they never show up in the report. They look like retyped copies of restaurants 1 and 2.
- **My raw tables vanished once.** Before this milestone the five `fp_` tables were gone from BigQuery, most likely because of the 60-day expiry BigQuery puts on tables made in its free sandbox. I reloaded them from `data/` and rebuilt. If `dbt snapshot` ever says `fp_restaurants` was not found, check this first.
- **`dim_restaurant` has 44 rows, not 42.** That's my Type 2 test plus the reload above (see SCD decisions). A fresh build has 42.
- **February 2025 has only four days.** That's why the last point on the revenue line drops to 554.58.
- **The report is a snapshot.** Import mode shows the data from the last refresh, and the star is only as fresh as the last dbt run.

## Run it yourself

The quickest way needs nothing but a browser: Google Cloud Shell has `git`, `bq` and Python already, and it's signed in as you.

**1. Open Cloud Shell and get the code.** In the Google Cloud console, pick a project (the free BigQuery sandbox is fine for one full build, but step 6 needs billing turned on), click the `>_` button at the top right, then:

```bash
git clone https://github.com/adoughan2015-cpu/food_delivery_star.git
cd food_delivery_star
```

**2. Load the raw data.** I spell out each schema because auto-detect would read `zip` as a number and drop the zero from Boston's 02108. If the tables are already there, add `--replace` to each `bq load`, or you'll get a second copy of every row.

```bash
bq --location=US mk --dataset final_project

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_customers data/fp_customers.csv \
  customer_id:INTEGER,first_name:STRING,last_name:STRING,email:STRING,phone:STRING,zip:STRING,city:STRING,state:STRING,loyalty_tier:STRING,signup_date:DATE

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_drivers data/fp_drivers.csv \
  driver_id:INTEGER,driver_name:STRING,vehicle_type:STRING,region:STRING,hire_date:DATE,status:STRING

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_menu_items data/fp_menu_items.csv \
  item_id:INTEGER,restaurant_id:INTEGER,item_name:STRING,item_category:STRING,base_price:FLOAT

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_restaurants data/fp_restaurants.csv \
  restaurant_id:INTEGER,restaurant_name:STRING,cuisine:STRING,zip:STRING,city:STRING,state:STRING,commission_rate:FLOAT,is_active:INTEGER

bq load --source_format=CSV --skip_leading_rows=1 final_project.fp_orders data/fp_orders.csv \
  order_id:INTEGER,order_datetime:DATETIME,customer_id:INTEGER,customer_name:STRING,customer_email:STRING,customer_city:STRING,customer_zip:STRING,customer_state:STRING,restaurant_id:INTEGER,restaurant_name:STRING,restaurant_cuisine:STRING,driver_id:INTEGER,item_id:INTEGER,item_name:STRING,item_category:STRING,unit_price:FLOAT,quantity:INTEGER,line_total:FLOAT,discount:FLOAT,tip:FLOAT,payment_method:STRING,order_status:STRING
```

**3. Install dbt and point it at BigQuery.**

```bash
python3 -m venv ~/dbt-env
source ~/dbt-env/bin/activate
pip install dbt-bigquery

mkdir -p ~/.dbt
cat > ~/.dbt/profiles.yml <<'EOF'
food_delivery_star:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: oauth
      project: "{{ env_var('GOOGLE_CLOUD_PROJECT') }}"
      dataset: fp_star
      location: US
      threads: 4
EOF
```

Cloud Shell sets `GOOGLE_CLOUD_PROJECT` for you and handles the sign-in, so `method: oauth` just works there. On your own machine, put your project ID in place of the `env_var` line and run `gcloud auth application-default login` first.

**4. Build it.**

```bash
dbt debug
dbt snapshot
dbt run
dbt test
```

`dbt test` should finish with PASS=16. To see the lineage graph, run `dbt docs generate`, then `dbt docs serve --port 8080`, and open **Web Preview > Preview on port 8080** in Cloud Shell.

**5. Check the counts.**

```sql
select 'fct_order_lines' as table_name, count(*) as row_count from fp_star.fct_order_lines
union all select 'fct_orders', count(*) from fp_star.fct_orders
union all select 'dim_customer', count(*) from fp_star.dim_customer
union all select 'dim_restaurant', count(*) from fp_star.dim_restaurant
union all select 'dim_menu_item', count(*) from fp_star.dim_menu_item
union all select 'dim_driver', count(*) from fp_star.dim_driver
union all select 'dim_date', count(*) from fp_star.dim_date;
```

You should get 4,988, 2,600, 200, 42, 214, 30 and 731.

**6. (Optional) Replay my Type 2 test.** This changes your source table for good, so try it in a spare project with billing turned on. The sandbox blocks `update`, and a second `dbt snapshot` runs a `merge`, which it blocks too:

```bash
bq query --use_legacy_sql=false 'update final_project.fp_restaurants set commission_rate = 0.15 where restaurant_id = 28'
dbt snapshot
dbt run
```

`fp_star.dim_restaurant` should now show two rows for restaurant 28: the 0.20 row closed and the 0.15 row current.

**7. Open the dashboard.** On Windows, open `dashboard/food_delivery_star.pbix` in Power BI Desktop. The data is saved inside. To point it at your own project, go to **Home > Transform data**, open **Advanced Editor** on each of the seven queries, swap my project ID for yours, then **Close & Apply** and **Refresh**.

**Prefer dbt Cloud (now the dbt platform)?** Fork this repo, create a dbt Cloud project with a BigQuery connection (upload a service account key that has BigQuery Data Editor and BigQuery Job User), set your development dataset to `fp_star`, connect your fork, and run the same commands from step 4 in the Studio IDE. Step 2 still has to happen first.

## What's in the repo

```text
food_delivery_star/
├── README.md
├── dbt_project.yml
├── data/                     the five raw CSVs for step 2
├── models/
│   ├── staging/              5 views, staging.yml (source + 4 tests)
│   ├── intermediate/         int_order_lines, int_orders
│   └── marts/                7 tables, marts.yml (12 tests), exposures.yml
├── snapshots/                snap_restaurants
├── tests/generic/            test_one_value_per_order, test_reconciles_with_stg_orders
├── analyses/                 analytical_queries.sql (Milestone 3 window queries)
├── ddl/                      star_schema_ddl.sql
├── dashboard/                food_delivery_star.pbix, food_delivery_star.pdf, page screenshots
└── docs/                     lineage.png, dbt_test.png, model_view.png
```
