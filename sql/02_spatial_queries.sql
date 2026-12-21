-- ============================================================================
-- GMT 352 – Geographical Information Systems | Final Project (W3 Queries)
-- Project: Urban Emergency Assembly Area & Post-Disaster Accessibility GIS
-- Contains 7 Spatial & Analytical SQL Queries supporting FR1-FR6, NFR1,
-- NFR3, and UN SDG 11 Indicators (11.5.1 & 11.b.2).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Q1 [FR2 | SDG 11.5.1 | Disaster Ops Manager]:
-- Neighborhood Capacity Deficit & Vulnerability Priority Ranking
-- Identifies neighborhoods whose total operational assembly area capacity
-- (2.5 m2/person) falls below resident population, prioritized by vuln_index.
-- ----------------------------------------------------------------------------
SELECT n.neighborhood_id,
       n.district,
       n.name AS neighborhood_name,
       n.population,
       n.vuln_index,
       COUNT(a.area_id) AS usable_area_count,
       COALESCE(SUM(a.max_capacity), 0) AS total_safe_capacity,
       (n.population - COALESCE(SUM(a.max_capacity), 0)) AS capacity_deficit,
       ROUND(100.0 * COALESCE(SUM(a.max_capacity), 0) / n.population, 1) AS coverage_pct
FROM neighborhood n
LEFT JOIN assembly_area a
       ON n.neighborhood_id = a.neighborhood_id
      AND a.status IN ('Standby', 'Open', 'Full')
GROUP BY n.neighborhood_id, n.district, n.name, n.population, n.vuln_index
HAVING (n.population - COALESCE(SUM(a.max_capacity), 0)) > 0
ORDER BY n.vuln_index DESC, capacity_deficit DESC
LIMIT 15;

-- ----------------------------------------------------------------------------
-- Q2 [FR3 | SDG 11.5.1 | Spatial Planning]:
-- 500 m Safe Walking Service-Area Gap Analysis
-- Counts residents in neighborhoods whose centroid is > 500 m away from
-- any usable (non-Closed, non-Maintenance) emergency assembly area.
-- ----------------------------------------------------------------------------
WITH active_areas AS (
    SELECT area_id, ST_Transform(geom, 32636) AS geom_m
    FROM assembly_area
    WHERE status IN ('Standby', 'Open', 'Full')
),
nbr_access AS (
    SELECT n.district,
           n.name,
           n.population,
           EXISTS (
               SELECT 1
               FROM active_areas aa
               WHERE ST_DWithin(ST_Centroid(ST_Transform(n.geom, 32636)), aa.geom_m, 500)
           ) AS within_500m
    FROM neighborhood n
)
SELECT district,
       COUNT(*) AS total_neighborhoods,
       COUNT(*) FILTER (WHERE within_500m) AS served_within_500m,
       COUNT(*) FILTER (WHERE NOT within_500m) AS underserved_beyond_500m,
       SUM(population) FILTER (WHERE NOT within_500m) AS exposed_population,
       ROUND(100.0 * COUNT(*) FILTER (WHERE within_500m) / COUNT(*), 1) AS pct_served
FROM nbr_access
GROUP BY district
ORDER BY pct_served ASC;

-- ----------------------------------------------------------------------------
-- Q3 [FR6 | Citizen Use Case]:
-- Top-5 Nearest Operational Assembly Areas with Remaining Capacity (KNN <->)
-- Example query location: Kizilay Square, Cankaya (32.8541 E, 39.9208 N)
-- ----------------------------------------------------------------------------
WITH user_loc AS (
    SELECT ST_SetSRID(ST_MakePoint(32.8541, 39.9208), 4326) AS pt
)
SELECT a.area_id,
       a.area_name,
       a.district,
       a.status,
       a.remaining_capacity,
       ROUND(ST_Distance(
           ST_Transform(a.geom, 32636),
           ST_Transform(u.pt, 32636)
       )::numeric, 1) AS distance_m
FROM v_public_assembly_status a
CROSS JOIN user_loc u
WHERE a.status IN ('Standby', 'Open')
  AND a.remaining_capacity > 0
ORDER BY a.geom <-> u.pt
LIMIT 5;

-- ----------------------------------------------------------------------------
-- Q4 [FR5 | Accessibility & Barrier-Free Routing Use Case]:
-- Unblocked, Wide, Low-Slope Access Roads Serving Active Assembly Areas
-- Excludes blocked segments (is_blocked = TRUE) and filters barrier-free
-- corridors (width >= 6.0 m, slope <= 5.0 deg) within 300 m of an area.
-- ----------------------------------------------------------------------------
SELECT a.area_id,
       a.name AS area_name,
       n.district,
       COUNT(r.road_id) FILTER (WHERE NOT r.is_blocked) AS open_roads_300m,
       COUNT(r.road_id) FILTER (WHERE r.is_blocked)     AS blocked_roads_300m,
       COUNT(r.road_id) FILTER (
           WHERE NOT r.is_blocked AND r.width_m >= 6.0 AND r.slope_deg <= 5.0
       ) AS barrier_free_corridors
FROM assembly_area a
JOIN neighborhood n ON a.neighborhood_id = n.neighborhood_id
LEFT JOIN road_segment r
       ON ST_DWithin(ST_Transform(a.geom, 32636), ST_Transform(r.geom, 32636), 300)
WHERE a.status IN ('Standby', 'Open', 'Full')
GROUP BY a.area_id, a.name, n.district
ORDER BY blocked_roads_300m DESC, barrier_free_corridors ASC
LIMIT 15;

-- ----------------------------------------------------------------------------
-- Q5 [FR3 | Critical Infrastructure Proximity]:
-- Operational Hospital & FireStation Proximity Summary (within 1,000 m)
-- Uses the precomputed AREA_FACILITY_LINK junction table.
-- ----------------------------------------------------------------------------
SELECT n.district,
       COUNT(DISTINCT a.area_id) AS total_areas,
       COUNT(DISTINCT l.area_id) FILTER (
           WHERE f.facility_type = 'Hospital' AND f.is_operational AND l.within_1km
       ) AS hospital_within_1km,
       COUNT(DISTINCT l.area_id) FILTER (
           WHERE f.facility_type = 'FireStation' AND f.is_operational AND l.within_1km
       ) AS firestation_within_1km,
       ROUND(AVG(l.distance_m) FILTER (WHERE f.facility_type = 'Hospital'), 1) AS avg_dist_hospital_m,
       ROUND(AVG(l.distance_m) FILTER (WHERE f.facility_type = 'FireStation'), 1) AS avg_dist_fire_m
FROM assembly_area a
JOIN neighborhood n ON a.neighborhood_id = n.neighborhood_id
LEFT JOIN area_facility_link l ON a.area_id = l.area_id
LEFT JOIN facility f ON l.facility_id = f.facility_id
GROUP BY n.district
ORDER BY n.district;

-- ----------------------------------------------------------------------------
-- Q6 [FR4 | SDG 11.b.2 | Field Inspector Audit Dashboard]:
-- Latest Inspection Status, Utility Readiness & Agency Activity
-- Uses PostgreSQL DISTINCT ON to retrieve each area's most recent audit.
-- ----------------------------------------------------------------------------
WITH latest_audit AS (
    SELECT DISTINCT ON (area_id)
           area_id, inspector_id, inspected_at, water_ok, electricity_ok, damage_level
    FROM inspection_report
    ORDER BY area_id, inspected_at DESC
)
SELECT n.district,
       COUNT(*) AS audited_areas,
       COUNT(*) FILTER (WHERE la.water_ok AND la.electricity_ok AND la.damage_level IN ('None','Minor')) AS fully_ready_areas,
       COUNT(*) FILTER (WHERE NOT la.water_ok) AS missing_water,
       COUNT(*) FILTER (WHERE NOT la.electricity_ok) AS missing_electricity,
       COUNT(*) FILTER (WHERE la.damage_level = 'Severe') AS severely_damaged,
       ROUND(100.0 * COUNT(*) FILTER (WHERE la.water_ok AND la.electricity_ok AND la.damage_level IN ('None','Minor')) / COUNT(*), 1) AS readiness_pct
FROM latest_audit la
JOIN assembly_area a ON la.area_id = a.area_id
JOIN neighborhood n ON a.neighborhood_id = n.neighborhood_id
GROUP BY n.district
ORDER BY readiness_pct ASC;

-- ----------------------------------------------------------------------------
-- Q7 [NFR1 | Spatial Performance Verification]:
-- Verifies GiST spatial index utilization for proximity lookups (< 500 ms).
-- ----------------------------------------------------------------------------
EXPLAIN ANALYZE
SELECT a.area_id, a.name, r.road_name, r.is_blocked
FROM assembly_area a
JOIN road_segment r
  ON ST_Intersects(a.geom, r.geom)
WHERE a.status = 'Open';
