-- Q9. Monthly maintenance cost with month-over-month change,
--     rolling 3-month average and running total
WITH job_cost AS (            -- one row per work order, parts added up FIRST (no double counting)
    SELECT w.work_order_id,
           w.completed_at,
           w.labour_cost + COALESCE(p.parts_cost, 0) AS total_cost
    FROM analytics.fact_work_order w
    LEFT JOIN (
        SELECT work_order_id, SUM(line_cost) AS parts_cost
        FROM analytics.fact_part_usage
        GROUP BY work_order_id
    ) p ON p.work_order_id = w.work_order_id
    WHERE w.status = 'Completed'
),
monthly AS (                  -- one row per month
    SELECT TO_CHAR(completed_at, 'YYYY-MM') AS month,
           SUM(total_cost) AS total_cost
    FROM job_cost
    GROUP BY TO_CHAR(completed_at, 'YYYY-MM')
)
SELECT month,
       ROUND(total_cost, 2) AS total_cost,
       ROUND(LAG(total_cost) OVER (ORDER BY month), 2) AS prev_month_cost,
       ROUND(100.0 * (total_cost - LAG(total_cost) OVER (ORDER BY month))
             / LAG(total_cost) OVER (ORDER BY month), 1) AS mom_change_pct,
       ROUND(AVG(total_cost) OVER (ORDER BY month
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS rolling_3m_avg,
       ROUND(SUM(total_cost) OVER (ORDER BY month), 2) AS running_total
FROM monthly
ORDER BY month;

-- Q10. Top 3 equipment models by downtime hours within each region
WITH model_downtime AS (
    SELECT s.region,
           e.model_name,
           ROUND(SUM(w.downtime_hours), 1) AS total_downtime_hours
    FROM analytics.fact_work_order w
    JOIN analytics.dim_equipment e      ON e.equipment_id = w.equipment_id
    JOIN analytics.dim_customer_site s  ON s.site_id = e.site_id
    WHERE w.maintenance_type = 'Corrective'
      AND w.status = 'Completed'
    GROUP BY s.region, e.model_name
),
ranked AS (
    SELECT region, model_name, total_downtime_hours,
           RANK() OVER (PARTITION BY region
                        ORDER BY total_downtime_hours DESC) AS rank_in_region
    FROM model_downtime
)
SELECT region, rank_in_region, model_name, total_downtime_hours
FROM ranked
WHERE rank_in_region <= 3
ORDER BY region, rank_in_region;