# Urban Emergency Assembly Area & Post-Disaster Accessibility GIS (Ankara)

**Course:** GMT 352 – Geographical Information Systems  
**Institution:** Hacettepe University, Faculty of Engineering, Department of Geomatics Engineering  
**Student:** Tolga Telli (2220674002)  
**Stage:** Week 1–3 (W1–W3) – Problem Definition, Design Diagrams & PostGIS Realisation  

---

## 1. Project Overview & Problem Definition

Rapid urbanization and high seismic exposure in metropolitan areas such as Ankara create critical challenges for post-disaster emergency response. While municipalities designate open spaces (parks, schoolyards, sports fields, and public squares) as emergency assembly areas, existing inventories frequently suffer from three major operational gaps:

1. **Unvalidated Spatial Capacity:** Assembly areas are often mapped as simple point locations without verifying whether their usable polygon area (m²) can accommodate the surrounding neighborhood population under minimum safety standards (2.5 m²/person).
2. **Post-Disaster Accessibility & Network Disruptions:** Standard proximity estimates ignore physical barriers and post-earthquake road blockages caused by building debris or infrastructure damage.
3. **Lack of Real-Time Readiness & Infrastructure Tracking:** Field inspection records regarding utility availability (potable water, electricity, sanitation) and structural safety are rarely integrated into a unified spatial database.

**Objective:** This project designs and implements a spatial database and GIS workflow in **PostgreSQL/PostGIS** and **QGIS** to evaluate emergency assembly area capacity, model pedestrian accessibility within safe walking thresholds (`500 m`), monitor critical infrastructure proximity (hospitals and fire stations), and track real-time field inspection statuses across Ankara.

---

## 2. UN Sustainable Development Goals (UN SDGs) Linkage

This geospatial engineering design directly contributes to **UN Sustainable Development Goal 11 (SDG 11): *Make cities and human settlements inclusive, safe, resilient and sustainable***.

### Target & Indicator Alignment

| UN SDG Target | Official UN Indicator | How This System Contributes to Measuring the Indicator |
| :--- | :--- | :--- |
| **Target 11.5:** By 2030, significantly reduce the number of deaths and the number of people affected and substantially decrease the direct economic losses relative to global GDP caused by disasters. | **Indicator 11.5.1:** *Number of deaths, missing persons and directly affected persons attributed to disasters per 100,000 population.* | Quantifies pre-disaster population exposure by calculating the exact number and percentage of residents per neighborhood living outside the `500 m` safe walking buffer or exceeding assembly area capacity (`< 2.5 m²/person`), enabling proactive risk mitigation before an event occurs. |
| **Target 11.b:** By 2020, substantially increase the number of cities and human settlements adopting and implementing integrated policies and plans towards inclusion, resource efficiency, mitigation and adaptation to climate change, and resilience to disasters. | **Indicator 11.b.2:** *Proportion of local governments that adopt and implement local disaster risk reduction strategies in line with national disaster risk reduction strategies.* | Provides municipal authorities and disaster agencies (AFAD) with auditable, repeatable spatial readiness metrics, field inspection compliance logs, and service-gap maps to support evidence-based urban resilience planning. |

---

## 3. Legal and Ethical Aspects

### 3.1 Legal Requirements & Data Protection
* **Personal Data Privacy (KVKK & GDPR):** In compliance with the Turkish Personal Data Protection Law No. 6698 (**KVKK**) and EU GDPR principles, the system does **not** collect, store, or track individual citizens' real-time GPS locations, national IDs, or personal health data. Population demand is modeled strictly using aggregated neighborhood-level demographic statistics. Field inspector tables store only official institutional IDs, agency affiliations, and assigned roles.
* **Open Data Licensing & Attribution:** Base spatial datasets—including urban parks/open spaces, road networks, and critical facilities—are sourced from **OpenStreetMap (OSM)** under the **Open Database License (ODbL 1.0)** and official public open-data portals, with full attribution maintained across all database outputs and cartographic deliverables.
* **Authoritative Disclaimer:** System outputs are designed for disaster preparedness, spatial planning, and decision support, and must be cross-verified with official AFAD operational directives during active emergencies.

### 3.2 Ethical Principles
* **Spatial Equity & Non-Discrimination:** Urban GIS models risk biasing infrastructure upgrades toward central or high-income districts if driven solely by raw infrastructure density. To ensure distributive justice, the data model incorporates a neighborhood-level **vulnerability index** (accounting for elderly and mobility-impaired population shares) to prioritize underserved districts.
* **Inclusive & Barrier-Free Accessibility:** Pedestrian routing and accessibility attributes account for road width and physical obstructions (`is_blocked`), ensuring safe, barrier-free access routes for children, elderly residents, and persons with disabilities.

---

## 4. Mini-World Definition & Stakeholders

### 4.1 Mini-World Scope
The mini-world represents the urban disaster-preparedness ecosystem of **Ankara, Türkiye**, encompassing:
* **Administrative Neighborhoods** with population counts, vulnerability indices, and polygon boundaries.
* **Emergency Assembly Areas** (parks, open squares, recreational grounds) modeled as polygons with computed surface areas, maximum safe capacities, current occupancy, and operational statuses.
* **Urban Road Segments** modeled as linestrings with road hierarchy, width, slope, and real-time blockage status (`is_blocked`).
* **Critical Support Facilities** (hospitals and fire stations) modeled as points linked to nearby assembly areas with metric distances.
* **Field Inspectors & Inspection Reports** capturing periodic and post-disaster site audits (structural damage level, water availability, and electricity status).

### 4.2 Stakeholders and System Usage

| Stakeholder / Actor | Role | How the System Serves Them |
| :--- | :--- | :--- |
| **Citizens (Public Users)** | End-users seeking safe shelter during an emergency | Query the nearest operational assembly area from a given coordinate, verify available capacity (`Open` vs. `Full`), and identify unobstructed pedestrian access routes. |
| **Field Inspectors (AFAD / Municipal Engineers)** | Authorized technical personnel conducting on-site audits | Submit timestamped inspection reports, update assembly area operational statuses (`Standby`, `Open`, `Maintenance`, `Closed`), record utility readiness, and flag blocked road segments. |
| **Disaster Operations Managers** | Municipal and emergency response decision-makers | Run spatial aggregation queries to identify neighborhoods with capacity deficits, monitor district-level readiness, and allocate mobile support units to high-risk zones. |
| **GIS Database Administrators** | Technical system maintainers | Manage PostGIS schema integrity, maintain GiST spatial indexes, validate geometries, and ingest updated OSM/municipal datasets. |

---

## 5. System Requirements (Requirements – I)

### 5.1 Functional Requirements (FR)
* **FR1 – Multi-Geometry Spatial Storage:** The system shall store polygon geometries for neighborhoods and assembly areas, linestring geometries for road segments, and point geometries for critical facilities in `EPSG:4326` (storage) and `EPSG:32636` / UTM Zone 36N (metric area and distance calculations).
* **FR2 – Automated Capacity & Deficit Evaluation:** The system shall calculate the maximum safe capacity of each assembly area using `Capacity = floor(Area_sqm / 2.5)` and compute neighborhood-level capacity surplus or deficit relative to resident population.
* **FR3 – Proximity & Service-Area Analysis:** The system shall identify residential zones falling within a `500 m` safe walking distance of active assembly areas and evaluate proximity (`<= 1,000 m`) to operational hospitals and fire stations.
* **FR4 – Dynamic Field Inspection Updates:** Authorized field inspectors shall be able to log inspection reports (`water_ok`, `electricity_ok`, `damage_level`), automatically updating the operational status of the corresponding assembly area.
* **FR5 – Disrupted Network Filtering:** Accessibility queries shall dynamically exclude road segments flagged as blocked (`is_blocked = TRUE`) when determining reachable assembly areas.
* **FR6 – Ranked Shelter Retrieval:** For any query point, the system shall return the top `k` nearest active assembly areas with available remaining capacity, ordered by metric distance.

### 5.2 Non-Functional Requirements (NFR)
* **NFR1 – Spatial Query Performance:** All spatial columns shall be indexed using GiST (`CREATE INDEX ... USING GIST`), ensuring spatial joins and proximity queries execute within `500 ms` for datasets exceeding 200 records per table.
* **NFR2 – Topological & Relational Integrity:** The database shall enforce primary keys, foreign key relationships, geometry validity (`ST_IsValid(geom)`), and domain constraints on status fields.
* **NFR3 – Role-Based Access Control (RBAC):** Public users shall have read-only (`SELECT`) access to non-sensitive spatial views, whereas write/update privileges (`INSERT`, `UPDATE`) on inspection and status tables shall be restricted to authenticated field inspectors and administrators.
* **NFR4 – OGC Standards Compliance:** All spatial tables, views, and functions shall adhere to OGC Simple Features specifications for seamless interoperability between PostgreSQL/PostGIS and QGIS.

---

## 6. Requirements – II (Traceability Matrix)

| Req ID | Requirement Summary | Design Artifacts (W2) | Database / SQL Implementation (W3) |
| :--- | :--- | :--- | :--- |
| **FR1** | Multi-geometry spatial storage (`Polygon`, `LineString`, `Point`, `EPSG:4326` / `32636`) | ER Diagram, Class Diagram | `neighborhood`, `assembly_area`, `road_segment`, `facility` |
| **FR2** | Automated capacity (`Area / 2.5 m² per person`) & deficit evaluation | Class Diagram (`calcMaxCapacity`), Use-Case | `01_create_schema_and_seed.sql` (`EPSG:32636`), **Q1** |
| **FR3** | `500 m` safe walking buffer & `1,000 m` critical facility proximity | ER Diagram (`AREA_FACILITY_LINK`), Use-Case | `area_facility_link` (lateral KNN), **Q2**, **Q5** |
| **FR4** | Dynamic field inspection updates driving lifecycle transitions | State-Machine Diagram, Class Diagram | Trigger `trg_sync_area_status`, **Q6** |
| **FR5** | Exclude blocked roads (`is_blocked = TRUE`) & flag barrier-free corridors | Use-Case (*Flag Blocked Roads*, *Barrier-Free Route*) | `road_segment` (`width_m`, `slope_deg`, `is_blocked`), **Q4** |
| **FR6** | Return top-`k` nearest active assembly areas with remaining capacity | Use-Case (*Search Nearest Assembly Area*) | `v_public_assembly_status`, KNN `<->` operator in **Q3** |
| **NFR1** | Spatial queries `< 500 ms` via GiST indexing | ER Diagram | `GIST` indexes on all 4 geometry columns, **Q7 (`EXPLAIN ANALYZE`)** |
| **NFR2** | PK/FK, domain checks & valid geometries | ER Diagram | `CHECK (ST_IsValid(geom))`, `CHECK (status IN ...)` |
| **NFR3** | KVKK compliance & read-only public access | Use-Case (Actor separation) | Anonymized `field_inspector`, view `v_public_assembly_status` |
| **NFR4** | OGC Simple Features interoperability | Class Diagram | PostGIS 3.x + QGIS integration |

---

## 7. System Design Diagrams (W2)

### Entity-Relationship (ER) Diagram (7 Entities)
![ER Diagram](diagrams/ER_diagram.png)

### UML Use-Case Diagram
![Use-Case Diagram](diagrams/Use_Case_diagram.png)

### UML Class Diagram
![Class Diagram](diagrams/UML_classdiagram.png)

### UML State-Machine Diagram (`AssemblyArea` Lifecycle)
![State-Machine Diagram](diagrams/State_Machine_diagram.png)

---

## 8. Database Realisation & Spatial Queries (W3)

* **Schema & Seeding (`sql/01_create_schema_and_seed.sql`):** 7 PostGIS tables populated with `>= 200` Ankara-georeferenced synthetic records per table (`neighborhood`: 207, `assembly_area`: 240, `road_segment`: 260, `facility`: 220 [120 hospitals, 100 fire stations], `field_inspector`: 205, `inspection_report`: 260, `area_facility_link`: 480), GiST spatial indexes, automated State-Machine trigger (`trg_sync_area_status`), and KVKK-compliant public view (`v_public_assembly_status`).
* **Queries (`sql/02_spatial_queries.sql`):** 7 spatial SQL queries covering neighborhood capacity deficit & vulnerability priority (**Q1**), 500 m safe walking coverage (**Q2**), KNN nearest open assembly area (**Q3**), blocked-road & barrier-free corridor check (**Q4**), hospital/fire station 1 km proximity (**Q5**), latest inspection readiness dashboard (**Q6**), and GiST index plan verification (**Q7**).

---

## 9. Project Roadmap

* [x] **Week 1 (8 Dec):** Active GitHub repo, UN SDGs, problem definition, legal/ethical aspects, Requirements – I.
* [x] **Week 2 (15 Dec):** Requirements – II traceability matrix, ER diagram (7 entities), and 3 UML diagrams (`diagrams/`).
* [x] **Week 3 (22 Dec):** PostgreSQL/PostGIS schema realisation (`>= 200` rows/table) and 7 spatial SQL queries (`sql/`).
* [ ] **Final Submission (27 Dec):** Real OSM Ankara dataset integration (`data/`), Scopus literature integration, and max 10-page final report uploaded to Hadi.
