# Delhi IGI Airport Security Queue Capacity Planning

**Tools:** SQLite (DB Browser) · Excel for Mac 16.109  
**Data:** DGCA via Vonter/india-aviation-traffic (ODbL) · OpenSky Network VIDP departures  
**Method:** M/M/c Erlang C queueing theory · Monte Carlo simulation · Excel Solver cost optimisation

---

## What This Project Does

India's domestic aviation hit a monthly record of 15.24 million passengers in November 2025. On 11 November 2025, a BCAS security directive mandated additional screening layers at Delhi IGI, lengthening queues during the morning peak. This project answers a specific operational question:

**How many security lanes does Delhi IGI need during peak hour to keep passenger wait time under the IATA 10-minute target, and what does it cost to staff them across the day?**

---

## Key Findings

| Finding | Value |
|---|---|
| Design month departing passengers | 2,685,952 (November 2025, DGCA) |
| Peak hour fraction | 6.13% at 7AM IST (derived from 21,485 real OpenSky departures) |
| Peak hour lambda | 91.47 passengers/minute |
| Minimum stable lanes (Erlang C) | 69 |
| Practical recommendation at 80% utilisation | 86 lanes |
| Erlang C wait at 69 lanes | 1.79 minutes vs IATA 10-minute target |
| Monte Carlo breach rate (500 iterations) | 0% |
| Optimal daily lane-hours (cost model) | 1,178 lane-hours/day |
| 86-lane recommendation holds at | 45-second service time |
| 86-lane recommendation goes UNSTABLE at | 60+ second service time (BCAS impact) |

---

## Data Sources

**DGCA passenger data** via [Vonter/india-aviation-traffic](https://github.com/Vonter/india-aviation-traffic) (ODbL licence). Monthly domestic city-pair data, April 2015 to April 2026, loaded into SQLite as `clean_city` (64,511 rows).

**OpenSky Network** VIDP departure data, November 2025. 21,485 flights loaded into `clean_opensky` with IST timestamps. Used to derive the real peak-hour fraction of 6.13% at 7AM. Non-commercial use with attribution per OpenSky terms.

---

## SQL Queries (queries.sql)

Eleven queries across two sessions:

**Session 2: Data Cleaning**
Creates `clean_city` from raw DGCA data with type casting and trimming.

**Session 3: Passenger Analysis**
- Q1: Delhi monthly passenger totals
- Q2: Annual growth rates with YoY LAG window function
- Q3: Seasonality analysis
- Q4: Month-on-month change using LAG and CASE
- Q5: Top 10 Delhi routes by volume in 2025
- Q6: November 2025 cross-check against all-India daily total
- Q7: Delhi monthly departing passengers only (feeds Capacity_Plan)

**Session 6: OpenSky Analysis**
- Q8: Day-by-day peak hour analysis across November 2025
- Q9: Monthly hourly distribution, identifies 7AM peak, derives 0.0613 fraction
- Q10: 2025 domestic airline market shares (T3 vs T1 carrier split)
- Q11: Full 24-hour departure distribution (feeds Hourly_Solver sheet)

---

## Excel Workbook Structure (AirportCapacityModel_FINAL.xlsx)

**Raw_Data** — DGCA monthly departing passengers, April 2015 to April 2026.

**Forecast** — FORECAST.ETS model projecting to November 2026. Retained for context. Capacity model sizes on November 2025 actuals, not the moderated 2026 forecast, which reflects West Asia airspace closures.

**Assumptions** — Single source for all model inputs with named sources. Key assumptions: 45-second service time (normal ops), 75-second post-BCAS, 0.0613 peak hour fraction (derived, not assumed), 0.8 target utilisation, 0.3 service time CV, 0.3 check-in counter usage fraction.

**Capacity_Plan** — Core Erlang C model. Derives lambda (91.47 pax/min), mu (1.3333 pax/min/lane), traffic intensity (68.60), minimum stable lanes (69), practical recommendation (86), wait time (1.79 min). Uses GAMMA.DIST for numerical stability at high lane counts.

**Monte_Carlo** — Discrete-event M/G/c simulation. 5,500 passengers, exponential inter-arrivals, Normal service times (CV=0.3). 500 iterations via Data Table, results frozen. Note: average simulated wait (0.15 min) is lower than Erlang C (1.79 min) not primarily because of CV difference, but because the simulation runs a single empty-start 60-minute horizon at 99.4% utilisation which never reaches steady state. Erlang C gives the correct steady-state answer. The simulation confirms zero passengers exceed 10 minutes in the transient opening period.

**Bottleneck** — Compares check-in (27.44 pax/min at 30% counter usage, wait 4.06 min) against security (1.79 min). Check-in is the binding constraint. Both stages meet their IATA targets.

**Dec2022_Backcheck** — Directional validation. December 2022 Delhi saw record congestion and government intervention. Model applied to December 2022 volumes (400,000 daily passengers) gives traffic intensity of 156, requiring 157 pooled lanes against 14 reported X-ray machines. Model correctly flags severe shortfall. Note: 157 is whole-airport pooled; 14 is a single-checkpoint indicator. Comparison is directional, not exact.

**Hourly_Solver** — 24-hour lane profile using real OpenSky hourly percentages. Minimum lanes derived per hour using Erlang C stability condition plus a one-lane correction where stability floor produces wait above 10 minutes (hours 0 and 15). Total: 1,131 lane-hours/day.

**Cost_Calc** — Economic optimisation. For each hour finds the lane count minimising total cost (lane operating cost + passenger waiting cost). Lane cost: Rs 3,500/lane-hour (5 CISF staff at Rs 700/person-hour). Passenger value of time: Rs 500/hour. Optimal solution: 1,178 lane-hours/day.

**Sensitivity** — Service time sensitivity table. Tests 30/45/60/75/90 second service times. Key finding: 86-lane practical recommendation is stable at 45 seconds but goes UNSTABLE at 60 seconds and above, well before the BCAS 75-second case. BCAS directive would require 115 minimum lanes and 143 at 80% utilisation.

**Dashboard** — Executive summary pulling live from all source sheets. Key metrics, hourly lane chart, wait time chart.

---

## Modelling Assumptions and Limitations

**Single-pool assumption.** All Delhi departing passengers are modelled as one M/M/c queue. Real terminals (T1, T2, T3) have separate security checkpoints. Pooling is more efficient than separate queues, so the true per-terminal requirement is somewhat above the pooled figures. This is a stated simplification, not an error.

**Peak hour fraction.** Derived from flight departure counts, not passenger counts. Assumes passenger load is proportional to flight frequency within the hour. Stated openly in the Hourly_Solver source column.

**Average day.** Model uses average daily passengers (2,685,952/30 = 89,532), not the IATA design-day peak. Using average day understates peak demand by approximately 10 to 30 percent. A design-day sensitivity would increase lane requirements proportionally.

**Service time.** 45 seconds per passenger is calibrated to a standard Indian domestic CISF lane with manual X-ray, shoe and belt removal. Lane throughput time, not passenger experience time. No published Indian airport timing data exists; this is an assumption, documented as such.

---

## How to Reproduce

1. Download `queries.sql` and run in DB Browser for SQLite against your own database loaded with the Vonter DGCA CSVs and OpenSky VIDP departure data.
2. Open `AirportCapacityModel_FINAL.xlsx`. All formulas are live. Press F9 if calculation is set to manual.
3. The Departures_Data sheet requires the Q11 hourly distribution result imported as CSV.

---

## Repository Structure

```
delhi-airport-security-capacity/
├── AirportCapacityModel_FINAL.xlsx    # Main deliverable, 11 sheets
├── queries.sql                        # 11 SQL queries, two sessions
├── hourly_distribution.csv            # OpenSky 24-hour flight distribution
├── README.md                          # This file
```

---

## Licence and Attribution

DGCA data via Vonter/india-aviation-traffic, Open Database Licence (ODbL). Attribution: DGCA/MoCA.  
OpenSky Network data used for non-commercial portfolio purposes with attribution.
