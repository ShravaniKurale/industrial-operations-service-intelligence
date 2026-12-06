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

-- Q11. Machines with repeat service requests (a request within 30 days of the previous one)
WITH req AS (
    SELECT equipment_id,
           created_at,
           LAG(created_at) OVER (PARTITION BY equipment_id
                                 ORDER BY created_at) AS prev_created_at
    FROM analytics.fact_service_request
),
repeats AS (
    SELECT equipment_id,
           COUNT(*) AS repeat_requests_30d
    FROM req
    WHERE prev_created_at IS NOT NULL
      AND created_at - prev_created_at <= INTERVAL '30 days'
    GROUP BY equipment_id
)
SELECT r.equipment_id,
       e.model_name,
       e.category,
       r.repeat_requests_30d
FROM repeats r
JOIN analytics.dim_equipment e ON e.equipment_id = r.equipment_id
ORDER BY r.repeat_requests_30d DESC, r.equipment_id;

-- Q12. Machines in the top 25% for BOTH downtime and maintenance cost
WITH job_cost AS (            -- one row per work order, parts added up first
    SELECT w.equipment_id,
           w.downtime_hours,
           w.labour_cost + COALESCE(p.parts_cost, 0) AS total_cost
    FROM analytics.fact_work_order w
    LEFT JOIN (
        SELECT work_order_id, SUM(line_cost) AS parts_cost
        FROM analytics.fact_part_usage
        GROUP BY work_order_id
    ) p ON p.work_order_id = w.work_order_id
    WHERE w.status = 'Completed'
),
per_machine AS (              -- one row per machine
    SELECT equipment_id,
           COALESCE(SUM(downtime_hours), 0) AS total_downtime_hours,
           SUM(total_cost)                  AS total_cost
    FROM job_cost
    GROUP BY equipment_id
),
scored AS (
    SELECT *,
           NTILE(4) OVER (ORDER BY total_downtime_hours DESC) AS downtime_quartile,
           NTILE(4) OVER (ORDER BY total_cost DESC)           AS cost_quartile
    FROM per_machine
)
SELECT s.equipment_id,
       e.model_name,
       e.category,
       ROUND(s.total_downtime_hours, 1) AS total_downtime_hours,
       ROUND(s.total_cost, 2)           AS total_cost
FROM scored s
JOIN analytics.dim_equipment e ON e.equipment_id = s.equipment_id
WHERE s.downtime_quartile = 1
  AND s.cost_quartile = 1
ORDER BY s.total_downtime_hours DESC;

-- Q13. Rank all suppliers by on-time delivery (delivered orders only)
WITH supplier_stats AS (
    SELECT sp.supplier_id,
           sp.supplier_name,
           COUNT(*) AS delivered_orders,
           COUNT(*) FILTER (WHERE po.actual_delivery_date <= po.promised_delivery_date) AS on_time_orders,
           ROUND(AVG(po.actual_delivery_date - po.promised_delivery_date), 1) AS avg_days_vs_promise
    FROM analytics.fact_purchase_order po
    JOIN analytics.dim_supplier sp ON sp.supplier_id = po.supplier_id
    WHERE po.status = 'Delivered'
    GROUP BY sp.supplier_id, sp.supplier_name
),
with_pct AS (
    SELECT *,
           ROUND(100.0 * on_time_orders / delivered_orders, 1) AS on_time_pct
    FROM supplier_stats
)
SELECT DENSE_RANK() OVER (ORDER BY on_time_pct DESC) AS delivery_rank,
       supplier_id, supplier_name, delivered_orders, on_time_pct, avg_days_vs_promise
FROM with_pct
ORDER BY delivery_rank, supplier_name;

-- Q14. Open Critical and High requests, oldest first
-- Reference date = "today" inside our fake world (1 March 2026)
SELECT r.request_id,
       r.priority,
       s.region,
       e.model_name,
       r.created_at,
       ROUND(EXTRACT(EPOCH FROM (TIMESTAMP '2026-03-01' - r.created_at)) / 86400, 1) AS age_days,
       r.sla_resolve_target_hours
FROM analytics.fact_service_request r
JOIN analytics.dim_equipment e     ON e.equipment_id = r.equipment_id
JOIN analytics.dim_customer_site s ON s.site_id = r.site_id
WHERE r.status = 'Open'
  AND r.priority IN ('Critical', 'High')
ORDER BY age_days DESC;

-- Q15. Top 10 most-used spare parts
SELECT p.part_id,
       p.part_name,
       p.part_category,
       COUNT(*)                     AS work_orders_used_on,
       SUM(u.quantity_used)         AS units_used,
       ROUND(SUM(u.line_cost), 2)   AS parts_cost
FROM analytics.fact_part_usage u
JOIN analytics.dim_spare_part p ON p.part_id = u.part_id
GROUP BY p.part_id, p.part_name, p.part_category
ORDER BY units_used DESC
LIMIT 10;

-- Q16. Top 10 machines by total downtime (corrective jobs)
WITH per_machine AS (
    SELECT equipment_id,
           COUNT(*)                        AS failures,
           ROUND(SUM(downtime_hours), 1)   AS total_downtime_hours
    FROM analytics.fact_work_order
    WHERE maintenance_type = 'Corrective' AND status = 'Completed'
    GROUP BY equipment_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY total_downtime_hours DESC, equipment_id) AS rn
    FROM per_machine
)
SELECT r.rn AS rank_no, r.equipment_id, e.model_name, e.category, s.region,
       r.failures, r.total_downtime_hours
FROM ranked r
JOIN analytics.dim_equipment e     ON e.equipment_id = r.equipment_id
JOIN analytics.dim_customer_site s ON s.site_id = e.site_id
WHERE r.rn <= 10
ORDER BY r.rn;

-- Q18. Resolution time by priority, with the median and SLA compliance
WITH resolved AS (
    SELECT priority, sla_resolve_target_hours,
           EXTRACT(EPOCH FROM (resolved_at - created_at)) / 3600 AS hours_to_resolve
    FROM analytics.fact_service_request
    WHERE status = 'Resolved'
)
SELECT priority,
       COUNT(*) AS resolved_requests,
       ROUND(AVG(hours_to_resolve)::numeric, 1) AS avg_resolution_hours,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY hours_to_resolve))::numeric, 1) AS median_resolution_hours,
       MAX(sla_resolve_target_hours) AS resolve_target_hours,
       ROUND(100.0 * COUNT(*) FILTER (WHERE hours_to_resolve <= sla_resolve_target_hours) / COUNT(*), 1) AS sla_compliance_pct
FROM resolved
GROUP BY priority
ORDER BY CASE priority WHEN 'Critical' THEN 1 WHEN 'High' THEN 2 WHEN 'Medium' THEN 3 ELSE 4 END;

-- Q19. 10 busiest technicians. The two fact tables are summed SEPARATELY, then joined.
WITH req AS (
    SELECT technician_id, COUNT(*) AS requests_assigned
    FROM analytics.fact_service_request
    GROUP BY technician_id
),
wo AS (
    SELECT technician_id,
           COUNT(*) AS work_orders,
           ROUND(SUM(active_repair_hours), 1) AS repair_hours
    FROM analytics.fact_work_order
    WHERE status = 'Completed'
    GROUP BY technician_id
)
SELECT t.technician_id, t.technician_name, t.region, t.skill_level,
       COALESCE(req.requests_assigned, 0) AS requests_assigned,
       COALESCE(wo.work_orders, 0)        AS work_orders,
       COALESCE(wo.repair_hours, 0)       AS repair_hours
FROM analytics.dim_technician t
LEFT JOIN req ON req.technician_id = t.technician_id
LEFT JOIN wo  ON wo.technician_id  = t.technician_id
ORDER BY requests_assigned DESC
LIMIT 10;

-- Q21. Failures and downtime per machine, by region
WITH machines AS (
    SELECT s.region, COUNT(*) AS machines
    FROM analytics.dim_equipment e
    JOIN analytics.dim_customer_site s ON s.site_id = e.site_id
    GROUP BY s.region
),
failures AS (
    SELECT s.region,
           COUNT(*) AS failures,
           ROUND(SUM(w.downtime_hours), 1) AS downtime_hours
    FROM analytics.fact_work_order w
    JOIN analytics.dim_equipment e     ON e.equipment_id = w.equipment_id
    JOIN analytics.dim_customer_site s ON s.site_id = e.site_id
    WHERE w.maintenance_type = 'Corrective' AND w.status = 'Completed'
    GROUP BY s.region
)
SELECT m.region, m.machines, f.failures,
       ROUND(f.failures::numeric / m.machines, 2)       AS failures_per_machine,
       f.downtime_hours,
       ROUND(f.downtime_hours / m.machines, 1)          AS downtime_hours_per_machine
FROM machines m
JOIN failures f ON f.region = m.region
ORDER BY downtime_hours_per_machine DESC;

-- Q22. Average corrective-job cost by machine age at completion
WITH job_cost AS (
    SELECT w.work_order_id, w.equipment_id, w.completed_at,
           w.labour_cost + COALESCE(p.parts_cost, 0) AS total_cost
    FROM analytics.fact_work_order w
    LEFT JOIN (
        SELECT work_order_id, SUM(line_cost) AS parts_cost
        FROM analytics.fact_part_usage
        GROUP BY work_order_id
    ) p ON p.work_order_id = w.work_order_id
    WHERE w.maintenance_type = 'Corrective' AND w.status = 'Completed'
),
aged AS (
    SELECT j.total_cost,
           (j.completed_at::date - e.installation_date) / 365.25 AS age_years
    FROM job_cost j
    JOIN analytics.dim_equipment e ON e.equipment_id = j.equipment_id
)
SELECT CASE WHEN age_years < 2 THEN '1) under 2 years'
            WHEN age_years < 4 THEN '2) 2 to 4 years'
            WHEN age_years < 6 THEN '3) 4 to 6 years'
            WHEN age_years < 8 THEN '4) 6 to 8 years'
            ELSE '5) 8+ years' END AS age_band,
       COUNT(*) AS jobs,
       ROUND(AVG(total_cost), 2) AS avg_cost_per_job
FROM aged
GROUP BY 1
ORDER BY 1;

-- Q25. Average days between a request and the machine's NEXT request, by model
WITH gaps AS (
    SELECT equipment_id, created_at,
           LEAD(created_at) OVER (PARTITION BY equipment_id ORDER BY created_at) AS next_created
    FROM analytics.fact_service_request
)
SELECT e.model_name,
       COUNT(*) AS gaps_measured,
       ROUND(AVG(EXTRACT(EPOCH FROM (g.next_created - g.created_at)) / 86400)::numeric, 1) AS avg_days_to_next_request
FROM gaps g
JOIN analytics.dim_equipment e ON e.equipment_id = g.equipment_id
WHERE g.next_created IS NOT NULL
GROUP BY e.model_name
ORDER BY avg_days_to_next_request;

-- Q26. Top 3 parts used in corrective jobs on the two failure-prone models found in Q2
WITH part_by_model AS (
    SELECT e.model_name, p.part_id, p.part_name,
           SUM(u.quantity_used) AS units_used
    FROM analytics.fact_part_usage u
    JOIN analytics.fact_work_order w  ON w.work_order_id = u.work_order_id
    JOIN analytics.dim_equipment e    ON e.equipment_id = w.equipment_id
    JOIN analytics.dim_spare_part p   ON p.part_id = u.part_id
    WHERE w.maintenance_type = 'Corrective' AND w.status = 'Completed'
    GROUP BY e.model_name, p.part_id, p.part_name
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY model_name
                                 ORDER BY units_used DESC, part_id) AS rn
    FROM part_by_model
)
SELECT model_name, rn AS rank_no, part_id, part_name, units_used
FROM ranked
WHERE rn <= 3 AND model_name IN ('AC-450', 'PM-220')
ORDER BY model_name, rn;

-- Q27. Headline KPIs in one row (use these to check Power BI later)
WITH job_cost AS (
    SELECT w.work_order_id,
           w.labour_cost + COALESCE(p.parts_cost, 0) AS total_cost
    FROM analytics.fact_work_order w
    LEFT JOIN (
        SELECT work_order_id, SUM(line_cost) AS parts_cost
        FROM analytics.fact_part_usage
        GROUP BY work_order_id
    ) p ON p.work_order_id = w.work_order_id
    WHERE w.status = 'Completed'
),
sla AS (
    SELECT COUNT(*) AS resolved,
           COUNT(*) FILTER (WHERE EXTRACT(EPOCH FROM (resolved_at - created_at)) / 3600
                                  <= sla_resolve_target_hours) AS met
    FROM analytics.fact_service_request
    WHERE status = 'Resolved'
)
SELECT (SELECT COUNT(*) FROM analytics.dim_equipment)                    AS total_equipment,
       (SELECT ROUND(SUM(total_cost), 2) FROM job_cost)                  AS total_maintenance_cost,
       (SELECT ROUND(SUM(downtime_hours), 1) FROM analytics.fact_work_order
         WHERE maintenance_type = 'Corrective' AND status = 'Completed') AS total_downtime_hours,
       (SELECT COUNT(*) FROM analytics.fact_service_request)             AS total_service_requests,
       (SELECT ROUND(100.0 * met / resolved, 1) FROM sla)                AS sla_compliance_pct,
       (SELECT ROUND(COUNT(*)::numeric / (SELECT COUNT(*) FROM analytics.dim_equipment), 2)
          FROM analytics.fact_work_order
         WHERE maintenance_type = 'Corrective' AND status = 'Completed') AS failures_per_machine;