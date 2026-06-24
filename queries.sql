-- Project: Airport Security Queue Capacity Planning, Delhi IGI
-- Data: DGCA via Vonter/india-aviation-traffic (ODbL) + OpenSky Network
-- Tool: SQLite via DB Browser

-- ============================================================
-- SESSION 2: DATA CLEANING
-- ============================================================

-- S2-A: Create notes table
CREATE TABLE IF NOT EXISTS notes (
    note_id    INTEGER PRIMARY KEY,
    stage      TEXT,
    decision   TEXT,
    reason     TEXT
);

-- S2-B: Create clean city table
CREATE TABLE clean_city AS
SELECT
    CAST(Year AS INTEGER)                AS Year,
    CAST(Month AS INTEGER)               AS Month,
    TRIM(City1)                          AS City1,
    TRIM(City2)                          AS City2,
    CAST(ROUND(PaxToCity2) AS INTEGER)   AS PaxToCity2,
    CAST(ROUND(PaxFromCity2) AS INTEGER) AS PaxFromCity2
FROM raw_city;

-- ============================================================
-- SESSION 3: SQL ANALYSIS
-- ============================================================

-- Q1: Delhi monthly passenger totals (EXPORTED: delhi_monthly_totals.csv)
SELECT
    Year,
    Month,
    SUM(PaxToCity2 + PaxFromCity2) AS total_pax
FROM clean_city
WHERE City1 = 'DELHI' OR City2 = 'DELHI'
GROUP BY Year, Month
ORDER BY Year ASC, Month ASC;

-- Q2: Annual growth rates with YoY change
WITH annual_totals AS (
    SELECT
        Year,
        SUM(PaxToCity2 + PaxFromCity2) AS yearly_pax
    FROM clean_city
    WHERE City1 = 'DELHI' OR City2 = 'DELHI'
    GROUP BY Year
)
SELECT
    Year,
    yearly_pax,
    LAG(yearly_pax) OVER (ORDER BY Year) AS prev_year_pax,
    ROUND(
        100.0 * (yearly_pax - LAG(yearly_pax) OVER (ORDER BY Year))
        / LAG(yearly_pax) OVER (ORDER BY Year),
    1) AS yoy_growth_pct
FROM annual_totals
ORDER BY Year;

-- Q3: Seasonality analysis (EXPORTED: delhi_seasonality.csv)
SELECT
    Month,
    ROUND(AVG(monthly_pax)) AS avg_pax,
    MAX(monthly_pax)        AS max_pax,
    MIN(monthly_pax)        AS min_pax
FROM (
    SELECT
        Year,
        Month,
        SUM(PaxToCity2 + PaxFromCity2) AS monthly_pax
    FROM clean_city
    WHERE (City1 = 'DELHI' OR City2 = 'DELHI')
      AND Year IN (2016,2017,2018,2019,2022,2023,2024,2025)
    GROUP BY Year, Month
) AS monthly_data
GROUP BY Month
ORDER BY avg_pax DESC;

-- Q4: Month on month change using LAG and CASE
WITH monthly_totals AS (
    SELECT
        Year,
        Month,
        SUM(PaxToCity2 + PaxFromCity2) AS monthly_pax
    FROM clean_city
    WHERE City1 = 'DELHI' OR City2 = 'DELHI'
    GROUP BY Year, Month
)
SELECT
    Year,
    Month,
    monthly_pax,
    LAG(monthly_pax) OVER (ORDER BY Year, Month) AS prev_month_pax,
    CASE
        WHEN LAG(Year) OVER (ORDER BY Year, Month) = Year
         AND LAG(Month) OVER (ORDER BY Year, Month) = Month - 1
        THEN ROUND(
            100.0 * (monthly_pax - LAG(monthly_pax) OVER (ORDER BY Year, Month))
            / LAG(monthly_pax) OVER (ORDER BY Year, Month),
        1)
        ELSE NULL
    END AS mom_change_pct
FROM monthly_totals
ORDER BY Year, Month;

-- Q5: Top 10 Delhi routes by volume in 2025 (EXPORTED: delhi_top_routes_2025.csv)
SELECT
    CASE
        WHEN City1 = 'DELHI' THEN City2
        ELSE City1
    END AS route_to_from,
    SUM(PaxToCity2 + PaxFromCity2) AS total_pax_2025
FROM clean_city
WHERE (City1 = 'DELHI' OR City2 = 'DELHI')
  AND Year = 2025
GROUP BY route_to_from
ORDER BY total_pax_2025 DESC
LIMIT 10;

-- Q6: November 2025 cross-check against all-India daily total
SELECT
    COUNT(*) AS days_in_data,
    SUM("Domestic (Departing Pax)") AS all_india_nov2025_pax,
    ROUND(
        100.0 * 5272083 / SUM("Domestic (Departing Pax)"),
    1) AS delhi_share_pct
FROM raw_daily
WHERE Date LIKE '2025-11%';

-- Q7: Delhi monthly departing passengers only (EXPORTED: delhi_monthly_departures.csv)
SELECT
    Year,
    Month,
    SUM(CASE WHEN City1 = 'DELHI' THEN PaxToCity2 ELSE 0 END) +
    SUM(CASE WHEN City2 = 'DELHI' THEN PaxFromCity2 ELSE 0 END) AS departing_pax
FROM clean_city
WHERE City1 = 'DELHI' OR City2 = 'DELHI'
GROUP BY Year, Month
ORDER BY Year ASC, Month ASC;

-- ============================================================
-- SESSION 6: OPENSKY ANALYSIS
-- ============================================================

-- Q8: Day by day peak hour analysis across November 2025
WITH daily_hourly AS (
    SELECT
        departure_date_ist,
        departure_hour_ist,
        COUNT(*) AS flights_in_hour
    FROM clean_opensky
    GROUP BY departure_date_ist, departure_hour_ist
),
daily_totals AS (
    SELECT
        departure_date_ist,
        SUM(flights_in_hour) AS total_flights_day
    FROM daily_hourly
    GROUP BY departure_date_ist
),
daily_peak AS (
    SELECT
        departure_date_ist,
        MAX(flights_in_hour) AS peak_hour_flights
    FROM daily_hourly
    GROUP BY departure_date_ist
)
SELECT
    dp.departure_date_ist,
    dt.total_flights_day,
    dp.peak_hour_flights,
    ROUND(100.0 * dp.peak_hour_flights / dt.total_flights_day, 2) AS peak_hour_pct
FROM daily_peak dp
JOIN daily_totals dt ON dp.departure_date_ist = dt.departure_date_ist
ORDER BY dp.departure_date_ist;

-- Q9: Monthly hourly distribution - identifies 7AM as consistent peak
-- Result: peak hour fraction = 43.9/716.2 = 0.0613 (6.13%)
SELECT
    departure_hour_ist,
    COUNT(*) AS total_flights_month,
    ROUND(COUNT(*) * 1.0 / 30, 1) AS avg_flights_per_day,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_monthly_total
FROM clean_opensky
WHERE departure_date_ist BETWEEN '2025-11-01' AND '2025-11-30'
GROUP BY departure_hour_ist
ORDER BY avg_flights_per_day DESC;

-- Q10: 2025 domestic airline market shares from DGCA carrier data
-- Air India + AIX = 27% combined (T3 carriers)
-- IndiGo 64.1% + Akasa 5.1% + SpiceJet 2.8% = 72% (T1 carriers)
-- Context for BCAS November 2025 directive impact on T3
SELECT
    Airline,
    ROUND(SUM("Passenger Number") * 100.0 /
        (SELECT SUM("Passenger Number")
         FROM raw_carrier
         WHERE Year = '2025'
         AND Type = 'ScheduledDomestic'
         AND Airline NOT IN ('Total Domestic','Total International')), 1) AS market_share_pct
FROM raw_carrier
WHERE Year = '2025'
AND Type = 'ScheduledDomestic'
AND Airline NOT IN ('Total Domestic','Total International')
GROUP BY Airline
ORDER BY market_share_pct DESC;

-- Q11: Hourly departure distribution from real OpenSky VIDP data
-- Used to derive hourly passenger fractions for Hourly_Solver sheet
SELECT 
    departure_hour_ist,
    COUNT(*) as flights,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 4) as pct_of_day
FROM clean_opensky
GROUP BY departure_hour_ist
ORDER BY departure_hour_ist;
