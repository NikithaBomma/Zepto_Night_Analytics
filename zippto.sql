use zippto_night_owl;
show tables;

describe cleaned_customers;
 describe cleaned_experiment;
 describe cleaned_orders;
 describe cleaned_riders;
 describe cleaned_stores;
 describe delivered_orders;
 describe refunds;
 
 
 #1.Total delivered orders after cleaning
 select count(*) as total_delevered_orders
 from delivered_orders;
 
 
 #2.Net GVM by city since launch
 show columns from delivered_orders;
 show columns from refunds;
 SELECT
    d.city,
    SUM(d.gmv) AS total_gmv,
    COALESCE(MAX(r.total_refunds), 0) AS total_refunds,
    SUM(d.gmv) - COALESCE(MAX(r.total_refunds), 0) AS net_gmv
FROM delivered_orders d
LEFT JOIN (
    SELECT
        city,
        SUM(ABS(gmv)) AS total_refunds
    FROM refunds
    WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
    GROUP BY city
) r
ON d.city = r.city
WHERE STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')
      >= '2026-09-28 00:00:00'
GROUP BY d.city
ORDER BY net_gmv DESC;


#3.what share of orders since launch are night orders(%)
SELECT
    COUNT(*) AS total_orders,

    SUM(
        CASE
            WHEN TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
                 >= '00:00:00'
             AND TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
                 < '04:00:00'
            THEN 1
            ELSE 0
        END
    ) AS night_orders,

    ROUND(
        SUM(
            CASE
                WHEN TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
                     >= '00:00:00'
                 AND TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
                     < '04:00:00'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS night_orders_percentage

FROM delivered_orders

WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
      >= '2026-09-28 00:00:00';


#4.Averege order value(Night vs Day)
SELECT
    CASE
        WHEN TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
             < '04:00:00'
        THEN 'Night'
        ELSE 'Day'
    END AS order_type,

    COUNT(*) AS total_orders,

    ROUND(AVG(gmv), 2) AS average_order_value

FROM delivered_orders

WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
      >= '2026-09-28 00:00:00'

GROUP BY order_type
ORDER BY average_order_value DESC;

#5.On-time Delivery Percentage(Night vs Day)
SELECT
    CASE
        WHEN TIME(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s'))
             < '04:00:00'
        THEN 'Night'
        ELSE 'Day'
    END AS order_type,

    COUNT(*) AS total_orders,

    SUM(
        CASE
            WHEN delivered_minutes <= promised_minutes
            THEN 1
            ELSE 0
        END
    ) AS on_time_orders,

    ROUND(
        SUM(
            CASE
                WHEN delivered_minutes <= promised_minutes
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS on_time_percentage

FROM delivered_orders

WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
      >= '2026-09-28 00:00:00'

GROUP BY order_type;


#6.Contribution Margin Per Order(Night vs Day)
show tables;
describe cleaned_riders;
describe cleaned_stores;

select * from cleaned_orders;

select MIN(created_at) AS first_order,
 MAX(created_at) AS last_order,
count(*) as total_orders
from delivered_orders;

select * from cost_rider_by_hour order by hour;
USE zippto_night_owl;

WITH RECURSIVE dates AS (
    SELECT DATE('2026-09-28') AS night_date

    UNION ALL

    SELECT DATE_ADD(night_date, INTERVAL 1 DAY)
    FROM dates
    WHERE night_date < (
        SELECT MAX(DATE(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')))
        FROM delivered_orders
    )
),

night_store_cost AS (
    SELECT
        COUNT(*) * 2300 AS total_store_cost
    FROM cleaned_stores s
    CROSS JOIN dates d
    WHERE LOWER(TRIM(CAST(s.night_enabled AS CHAR)))
          IN ('1', 'true', 'yes')
),

order_data AS (
    SELECT
        CASE
            WHEN HOUR(STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')) < 4
            THEN 'Night'
            ELSE 'Day'
        END AS period,

        COUNT(*) AS total_orders,

        SUM(
            (COALESCE(d.gmv, 0) - COALESCE(d.discount, 0)) * 0.22
            + COALESCE(d.delivery_fee, 0)
        ) AS net_revenue,

        SUM(COALESCE(r.rider_cost_per_order, 0)) AS rider_cost,

        COUNT(*) * 7 AS packaging_cost

    FROM delivered_orders d

    LEFT JOIN cost_rider_by_hour r
        ON HOUR(STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')) = r.hour

    WHERE STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'

    GROUP BY period
)

SELECT
    o.period,
    o.total_orders,
    ROUND(o.net_revenue, 2) AS net_revenue,
    ROUND(o.rider_cost, 2) AS rider_cost,
    ROUND(o.packaging_cost, 2) AS packaging_cost,

    ROUND(
        CASE
            WHEN o.period = 'Night'
            THEN n.total_store_cost
            ELSE 0
        END, 2
    ) AS night_store_cost,

    ROUND(
        o.net_revenue
        - o.rider_cost
        - o.packaging_cost
        - CASE
            WHEN o.period = 'Night'
            THEN n.total_store_cost
            ELSE 0
          END,
        2
    ) AS total_contribution_margin,

    ROUND(
        (
            o.net_revenue
            - o.rider_cost
            - o.packaging_cost
            - CASE
                WHEN o.period = 'Night'
                THEN n.total_store_cost
                ELSE 0
              END
        ) / NULLIF(o.total_orders, 0),
        2
    ) AS contribution_margin_per_order

FROM order_data o
CROSS JOIN night_store_cost n
ORDER BY o.period;

#7.Which city has the most negative contribution margin per night order?

USE zippto_night_owl;

WITH night_orders AS (
    SELECT
        d.order_id,
        d.city,
        d.gmv,
        d.discount,
        d.delivery_fee,
        d.created_at,
        d.rider_id,
        d.store_id
    FROM delivered_orders d
    WHERE STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
      AND HOUR(STR_TO_DATE(d.created_at, '%Y-%m-%d %H:%i:%s')) < 4
),

city_margin AS (
    SELECT
        n.city,
        COUNT(*) AS night_orders,

        SUM(
            (COALESCE(n.gmv, 0) - COALESCE(n.discount, 0)) * 0.22
            + COALESCE(n.delivery_fee, 0)
        ) AS net_revenue,

        SUM(COALESCE(r.rider_cost_per_order, 0)) AS rider_cost,

        COUNT(*) * 7 AS packaging_cost

    FROM night_orders n
    LEFT JOIN cost_rider_by_hour r
        ON HOUR(STR_TO_DATE(n.created_at, '%Y-%m-%d %H:%i:%s')) = r.hour
    GROUP BY n.city
)

SELECT
    city,
    night_orders,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(rider_cost, 2) AS rider_cost,
    ROUND(packaging_cost, 2) AS packaging_cost,

    ROUND(
        (net_revenue - rider_cost - packaging_cost)
        / NULLIF(night_orders, 0),
        2
    ) AS contribution_margin_per_night_order

FROM city_margin
ORDER BY contribution_margin_per_night_order ASC
LIMIT 1;

#8.Night Repeat Rate.Business question: Of customers who placed at least one night order since launch, what percentage placed 2 or more night orders?
USE zippto_night_owl;

WITH customer_night_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS night_order_count
    FROM delivered_orders
    WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
      AND HOUR(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')) < 4
    GROUP BY customer_id
)

SELECT
    COUNT(*) AS total_night_customers,

    SUM(
        CASE
            WHEN night_order_count >= 2 THEN 1
            ELSE 0
        END
    ) AS repeat_night_customers,

    ROUND(
        100.0 * SUM(
            CASE
                WHEN night_order_count >= 2 THEN 1
                ELSE 0
            END
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS night_repeat_rate_percentage

FROM customer_night_orders;

#9.: Refund Rate — Night vs Day.Business question: What percentage of GMV was refunded for night orders compared with day orders since launch?
USE zippto_night_owl;

WITH order_period AS (
    SELECT
        order_id,
        CASE
            WHEN HOUR(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')) < 4
            THEN 'Night'
            ELSE 'Day'
        END AS period,
        SUM(gmv) AS order_gmv
    FROM delivered_orders
    WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
    GROUP BY order_id, period
),

refund_by_order AS (
    SELECT
        order_id,
        SUM(ABS(gmv)) AS refunded_gmv
    FROM refunds
    WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
    GROUP BY order_id
)

SELECT
    o.period,
    COUNT(*) AS total_orders,
    ROUND(SUM(o.order_gmv), 2) AS total_gmv,
    ROUND(SUM(COALESCE(r.refunded_gmv, 0)), 2) AS refunded_gmv,

    ROUND(
        100.0 * SUM(COALESCE(r.refunded_gmv, 0))
        / NULLIF(SUM(o.order_gmv), 0),
        2
    ) AS refund_rate_percentage

FROM order_period o
LEFT JOIN refund_by_order r
    ON o.order_id = r.order_id

GROUP BY o.period
ORDER BY o.period;

#10.Duplicate Order Rows Removed.Business question: How many duplicate order rows were removed during data cleaning?
USE zippto_night_owl;

SELECT
    (SELECT COUNT(*) FROM cleaned_orders) AS cleaned_order_rows,
    (SELECT COUNT(DISTINCT order_id) FROM cleaned_orders) AS unique_order_ids,
    (
        SELECT COUNT(*) - COUNT(DISTINCT order_id)
        FROM cleaned_orders
    ) AS duplicate_order_rows_remaining;

#11.Raw Rows with Timestamps Stamped UTC.Business question: How many raw order rows originally had timestamps stamped as UTC?
SELECT
    COUNT(*) AS total_raw_rows,
    SUM(
        CASE
            WHEN created_at LIKE '%Z'
              OR created_at LIKE '%+00:00'
              OR created_at LIKE '%+0000'
            THEN 1
            ELSE 0
        END
    ) AS utc_timestamp_rows
FROM cleaned_orders;

#12.Free Delivery vs Control, Compare night orders per assigned user for the free-delivery group versus the control group since launch, and calculate the percentage lift
USE zippto_night_owl;

WITH assigned_users AS (
    SELECT
        customer_id,
        experiment_group
    FROM cleaned_experiment
),

night_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS night_order_count
    FROM delivered_orders
    WHERE STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')
          >= '2026-09-28 00:00:00'
      AND HOUR(STR_TO_DATE(created_at, '%Y-%m-%d %H:%i:%s')) < 4
    GROUP BY customer_id
),

group_results AS (
    SELECT
        a.experiment_group,
        COUNT(DISTINCT a.customer_id) AS assigned_users,
        SUM(COALESCE(n.night_order_count, 0)) AS total_night_orders
    FROM assigned_users a
    LEFT JOIN night_orders n
        ON a.customer_id = n.customer_id
    GROUP BY a.experiment_group
)

SELECT
    experiment_group,
    assigned_users,
    total_night_orders,
    ROUND(total_night_orders / NULLIF(assigned_users, 0), 4)
        AS night_orders_per_assigned_user
FROM group_results;
