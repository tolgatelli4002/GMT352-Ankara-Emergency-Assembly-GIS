-- ============================================================================
-- GMT 352 – Geographical Information Systems | Final Submission (W4)
-- Script: 03_real_osm_integration.sql
-- Purpose: PostGIS validation, indexing, metric capacity computation, and
--          proximity queries on REAL OpenStreetMap (OSM) Ankara layers
--          downloaded via QGIS QuickOSM and imported into gmt352_ankara_gis.
--
-- Expected imported table names (geometry column = geom, EPSG:4326):
--   1. osm_ankara_parks          (QuickOSM: leisure = park, multipolygons)
--   2. osm_ankara_hospitals      (QuickOSM: amenity = hospital, points OR multipolygons)
--   3. osm_ankara_fire_stations  (QuickOSM: amenity = fire_station, points OR multipolygons)
--
-- Data License: © OpenStreetMap contributors (ODbL 1.0)
-- ============================================================================

-- 0. Inspect row counts & geometry types right after QGIS import
SELECT 'osm_ankara_parks' AS layer, COUNT(*) AS row_count,
       string_agg(DISTINCT GeometryType(geom), ', ') AS geom_types,
       string_agg(DISTINCT ST_SRID(geom)::text, ', ') AS srids
FROM osm_ankara_parks
UNION ALL
SELECT 'osm_ankara_hospitals', COUNT(*),
       string_agg(DISTINCT GeometryType(geom), ', '),
       string_agg(DISTINCT ST_SRID(geom)::text, ', ')
FROM osm_ankara_hospitals
UNION ALL
SELECT 'osm_ankara_fire_stations', COUNT(*),
       string_agg(DISTINCT GeometryType(geom), ', '),
       string_agg(DISTINCT ST_SRID(geom)::text, ', ')
FROM osm_ankara_fire_stations;

-- 1. Build GiST spatial indexes (NFR1) & refresh planner statistics
CREATE INDEX IF NOT EXISTS idx_osm_parks_geom         ON osm_ankara_parks         USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_osm_hospitals_geom     ON osm_ankara_hospitals     USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_osm_fire_stations_geom ON osm_ankara_fire_stations USING GIST (geom);

ANALYZE osm_ankara_parks;
ANALYZE osm_ankara_hospitals;
ANALYZE osm_ankara_fire_stations;

-- 2. Create normalized real-world candidate assembly-area table (valid Polygons/MultiPolygons)
--    Applies ST_MakeValid for topological integrity (NFR2), calculates exact metric area (m2)
--    in EPSG:32636 (UTM Zone 36N), and estimates capacity at 2.5 m2/person (FR2).
--    Minimum usable threshold: 1,000 m2 (excludes tiny median strips / pocket planters).
DROP TABLE IF EXISTS real_assembly_candidates;
CREATE TABLE real_assembly_candidates AS
SELECT row_number() OVER () AS candidate_id,
       osm_id,
       COALESCE(NULLIF(TRIM(name), ''), 'Unnamed OSM Park') AS park_name,
       ROUND(ST_Area(ST_Transform(ST_MakeValid(geom), 32636))::numeric, 2) AS area_sqm,
       FLOOR(ST_Area(ST_Transform(ST_MakeValid(geom), 32636)) / 2.5)::integer AS est_capacity,
       ST_Transform(ST_MakeValid(geom), 4326) AS geom
FROM osm_ankara_parks
WHERE geom IS NOT NULL
  AND GeometryType(geom) IN ('POLYGON', 'MULTIPOLYGON')
  AND ST_Area(ST_Transform(ST_MakeValid(geom), 32636)) >= 1000;

ALTER TABLE real_assembly_candidates ADD PRIMARY KEY (candidate_id);
CREATE INDEX idx_real_assembly_geom ON real_assembly_candidates USING GIST (geom);
ANALYZE real_assembly_candidates;

-- 3. Summary statistics of real Ankara OSM assembly candidates (copy into Final Report!)
SELECT COUNT(*) AS total_valid_parks_ge_1000m2,
       ROUND(SUM(area_sqm) / 1000000.0, 2) AS total_area_km2,
       ROUND(AVG(area_sqm)::numeric, 1) AS avg_area_sqm,
       SUM(est_capacity) AS total_est_capacity,
       MAX(est_capacity) AS largest_park_capacity
FROM real_assembly_candidates;

-- Top 10 largest real OSM parks in Ankara by safe capacity
SELECT candidate_id, park_name, area_sqm, est_capacity
FROM real_assembly_candidates
ORDER BY area_sqm DESC
LIMIT 10;

-- 4. Q8 [W4 Real Data | FR3]:
--    Critical Support Facility Proximity for Real OSM Parks (within 1,000 m)
--    Uses ST_PointOnSurface so it works whether hospitals/fire stations were
--    imported as OSM points OR multipolygons.
WITH hosp_pts AS (
    SELECT osm_id,
           COALESCE(NULLIF(TRIM(name), ''), 'Unnamed Hospital') AS hosp_name,
           ST_Transform(ST_PointOnSurface(ST_MakeValid(geom)), 32636) AS geom_m
    FROM osm_ankara_hospitals
    WHERE geom IS NOT NULL
),
fire_pts AS (
    SELECT osm_id,
           COALESCE(NULLIF(TRIM(name), ''), 'Unnamed Fire Station') AS fire_name,
           ST_Transform(ST_PointOnSurface(ST_MakeValid(geom)), 32636) AS geom_m
    FROM osm_ankara_fire_stations
    WHERE geom IS NOT NULL
),
cand_m AS (
    SELECT candidate_id, park_name, est_capacity,
           ST_Transform(geom, 32636) AS geom_m
    FROM real_assembly_candidates
)
SELECT COUNT(*) AS total_candidate_parks,
       COUNT(*) FILTER (
           WHERE EXISTS (SELECT 1 FROM hosp_pts h WHERE ST_DWithin(c.geom_m, h.geom_m, 1000))
       ) AS parks_within_1km_hospital,
       COUNT(*) FILTER (
           WHERE EXISTS (SELECT 1 FROM fire_pts f WHERE ST_DWithin(c.geom_m, f.geom_m, 1000))
       ) AS parks_within_1km_firestation,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE EXISTS (SELECT 1 FROM hosp_pts h WHERE ST_DWithin(c.geom_m, h.geom_m, 1000))
       ) / NULLIF(COUNT(*), 0), 1) AS pct_near_hospital,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE EXISTS (SELECT 1 FROM fire_pts f WHERE ST_DWithin(c.geom_m, f.geom_m, 1000))
       ) / NULLIF(COUNT(*), 0), 1) AS pct_near_firestation
FROM cand_m c;

-- 5. Q9 [W4 Real Data | Cross-Check with Synthetic Sector Grid]:
--    How many real Ankara OSM parks (>= 1,000 m2) fall inside each modeled district?
SELECT n.district,
       COUNT(DISTINCT c.candidate_id) AS real_osm_parks_in_grid,
       COALESCE(SUM(c.est_capacity), 0) AS real_osm_park_capacity,
       SUM(n.population) AS modeled_district_population
FROM neighborhood n
LEFT JOIN real_assembly_candidates c
       ON ST_Intersects(n.geom, c.geom)
GROUP BY n.district
ORDER BY real_osm_parks_in_grid DESC;

-- 6. Q10 [W4 Real Data | NFR1 Performance Check]:
--    Run twice and record the 2nd (warm cache) Execution Time for the report.
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.park_name, h.name AS hospital_name,
       ROUND(ST_Distance(ST_Transform(c.geom, 32636), ST_Transform(h.geom, 32636))::numeric, 1) AS distance_m
FROM real_assembly_candidates c
JOIN osm_ankara_hospitals h
  ON ST_DWithin(ST_Transform(c.geom, 32636), ST_Transform(h.geom, 32636), 1000)
LIMIT 50;
