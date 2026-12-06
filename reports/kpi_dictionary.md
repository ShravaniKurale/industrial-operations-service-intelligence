# KPI Dictionary

All data is SYNTHETIC. Company: AeroTech Industrial Systems (fictional).

## SLA policy (invented for this project)
| Priority | Respond within (hrs) | Resolve within (hrs) |
|---|---|---|
| Critical | 2 | 24 |
| High | 4 | 48 |
| Medium | 8 | 120 |
| Low | 24 | 240 |

## KPI definitions
| KPI | Numerator | Denominator | Date basis | Exclusions |
|---|---|---|---|---|
| Total Maintenance Cost | labour cost + parts cost | none (sum) | work order completion date | work orders not completed |
| Total Downtime Hours | sum of hours from machine stop to restoration | none (sum) | completion date | preventive work orders |
| Failure Rate | count of completed corrective work orders | number of machines | completion date | preventive work orders |
| MTBF | total running hours | number of failures | completion date | machines with zero failures show as "no failures" |
| MTTR | sum of active repair hours | number of corrective jobs | completion date | preventive work orders |
| Avg Response Time | sum of (first response - created) hours | requests with a response | request created date | requests with no response yet |
| Avg Resolution Time | sum of (resolved - created) hours | resolved requests | request created date | open requests |
| SLA Compliance % | resolved requests within resolve target | all resolved requests | request created date | open requests |
| Supplier On-Time % | orders delivered on or before promised date | all delivered orders | order date | undelivered orders |
| Avg Lead Time (days) | sum of (delivery date - order date) | delivered orders | order date | undelivered orders |

## Known simplifications
- Running hours = installed days x 24 minus downtime hours.
- Inventory turnover and low-stock KPIs are excluded (no stock-movement table).