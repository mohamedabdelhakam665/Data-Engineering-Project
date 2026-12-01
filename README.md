
# Chicago Crimes Data Engineering Pipeline

An end-to-end Data Engineering project that processes Chicago Crimes data using Python, PostgreSQL, Docker, SQL, and Kestra.

**Pipeline:** Extract → Clean → Load → Data Quality Checks

---

## Project Architecture

```text
Chicago Crimes CSV
        |
        v
   Phase 1: Ingestion
        |
        v
   PostgreSQL Raw Table
        |
        v
   Phase 2: Cleaning
        |
        v
   clean.stg_crimes
        |
        v
   Phase 3: SQL Transformations
        |
        v
   Analytical Data Model
        |
        v
   Phase 4: Data Quality Checks
        |
        v
   Validated Analytical Data
```

## Technologies Used

- Python 3.13
- PostgreSQL 18
- Docker & Docker Compose
- Kestra
- Pandas
- SQLAlchemy
- SQL
- uv

---

# Phase 1 – Docker Setup & Data Ingestion

### 1. Stop the other PostgreSQL container to avoid port conflicts

```bash
docker stop pg_test
```

### 2. Start PostgreSQL and pgAdmin using Docker Compose

```bash
docker compose up -d
```

### 3. Check running containers

```bash
docker compose ps
```

### 4. Connect PostgreSQL container to the project network

```bash
docker inspect dataengineeringproject-pgdatabase-1 \
  --format '{{json .NetworkSettings.Networks}}' \
  | grep -q 'dataengineeringproject_default' \
  || docker network connect --alias pgdatabase \
  dataengineeringproject_default \
  dataengineeringproject-pgdatabase-1
```

### 5. Test PostgreSQL hostname resolution

```bash
docker run --rm \
  --network=dataengineeringproject_default \
  postgres:18 \
  getent hosts pgdatabase
```

### 6. Build the ingestion Docker image

```bash
docker build -t chicago_crimes_ingest:v001 .
```

### 7. Run the ingestion container

```bash
docker run -it --rm \
  --network=dataengineeringproject_default \
  chicago_crimes_ingest:v001 \
  --pg-host=pgdatabase \
  --target-table=chicago_crimes
```

### Expected Output

- Read Chicago Crimes CSV data.
- Extract total records and columns.
- Load raw data into PostgreSQL.
- Record ingestion execution metadata.

**Output Table:** `public.chicago_crimes`

---

# Phase 2 – Data Cleaning & Transformation

The second phase cleans and prepares raw data before analytical modeling.

### 1. Run the cleaning process

```bash
docker run --rm \
  --network=dataengineeringproject_default \
  -e PG_HOST=pgdatabase \
  --entrypoint python \
  chicago_crimes_ingest:v001 \
  /code/scripts/run_pipeline.py \
  --step=clean
```

### 2. Cleaning Operations

The `clean_data.py` script performs the following operations:

- Normalize column names.
- Remove leading and trailing spaces.
- Convert text values to uppercase.
- Replace empty strings with NULL values.
- Handle missing location descriptions.
- Convert crime dates into datetime format.
- Convert numerical columns into appropriate data types.
- Convert arrest and domestic values into Boolean values.
- Remove records with missing key fields.
- Remove future crime dates.
- Remove duplicate records.
- Set invalid ward values outside the range of 1–50 to NULL.

### 3. Data Cleaning Statistics

| Metric | Description |
|---|---|
| `raw_rows` | Original number of records |
| `dropped_missing_key` | Records removed due to missing key fields |
| `dropped_future_dates` | Records removed due to future dates |
| `dropped_duplicates` | Duplicate records removed |
| `ward_set_null` | Invalid ward values converted to NULL |
| `clean_rows` | Final number of cleaned records |

### Expected Output

Cleaned data is saved in PostgreSQL under the `clean` schema.

**Output Table:** `clean.stg_crimes`

---

# Phase 3 – Data Loading & Analytical Modeling

This phase transforms cleaned staging data into an analytical database model using SQL.

### 1. Run the loading process

```bash
docker run --rm \
  --network=dataengineeringproject_default \
  -e PG_HOST=pgdatabase \
  --entrypoint python \
  chicago_crimes_ingest:v001 \
  /code/scripts/run_pipeline.py \
  --step=load
```

### 2. SQL Execution

The loading process executes three SQL scripts in sequence.

**01_create_tables.sql**

- Create analytical database tables.
- Prepare fact and dimension structures.

**02_load_from_staging.sql**

- Extract data from `clean.stg_crimes`.
- Populate analytical tables.
- Load crime facts and related dimensions.

**03_analytical_views.sql**

- Create analytical SQL views.
- Prepare data for reporting and analysis.

### 3. Analytical Data Model

| Table | Purpose |
|---|---|
| `fact_crimes` | Stores crime event records |
| `dim_iucr` | Stores crime classification information |
| `dim_location` | Stores location-related information |

### Expected Output

- `clean.fact_crimes`
- Related dimension tables.
- Analytical SQL views.

---

# Phase 4 – Data Quality Checks & Failure Testing

The final phase validates analytical data to ensure data integrity and consistency.

### 1. Run Data Quality Checks

```bash
docker run --rm \
  --network=dataengineeringproject_default \
  -e PG_HOST=pgdatabase \
  --entrypoint python \
  chicago_crimes_ingest:v001 \
  /code/scripts/run_pipeline.py \
  --step=check
```

### 2. Data Quality Rules

The quality checks validate:

- Primary key uniqueness.
- Duplicate crime records.
- Foreign key integrity.
- Missing crime dates.
- Invalid latitude and longitude values.
- Invalid ward values.
- Future crime dates.
- Empty staging tables.
- Cleaned record counts compared with raw records.

### Expected Output

Each validation rule returns:

- `PASS` – No data quality issues detected.
- `FAIL` – Data quality issues detected.

The pipeline raises a `DataQualityError` when validation failures are found.

### 3. Failure Testing (Optional)

To demonstrate that the quality checks can detect incorrect data, run:

```bash
docker run --rm \
  --network=dataengineeringproject_default \
  -e PG_HOST=pgdatabase \
  --entrypoint python \
  chicago_crimes_ingest:v001 \
  /code/scripts/test_bad_data.py
```

This test:

1. Inserts an intentionally invalid crime record.
2. Introduces an invalid ward value.
3. Uses an out-of-range future crime date.
4. Executes the data quality checks.
5. Confirms that invalid data is detected.
6. Deletes the test record afterward.

**Expected Result:** The test intentionally returns a non-zero exit code after detecting invalid data. This is an expected failure and demonstrates that the validation system works.

---

# Kestra – Workflow Orchestration

Kestra orchestrates the complete pipeline by executing each phase in sequence.

### Main Workflow

```text
          main_pipeline
                |
                v
            Ingestion
                |
                v
             Cleaning
                |
                v
              Loading
                |
                v
          Quality Checks
                |
                v
          Pipeline Success
```

### Workflow Tasks

| Task | Description |
|---|---|
| `ingestion` | Extract CSV data and load it into PostgreSQL |
| `cleaning` | Clean raw data and create staging data |
| `loading` | Execute SQL transformations and populate analytical tables |
| `quality_checks` | Validate analytical data |
| `bad_data_test` | Optional failure-testing task |

### Failure Simulation

The workflow includes a Boolean input:

`simulate_failure`

- `false`: Run the normal pipeline.
- `true`: Run the additional `bad_data_test` task to demonstrate data quality failure detection.

### Scheduled Execution

The workflow is configured to run every two minutes using the `Africa/Cairo` timezone.

---

# Logging & Monitoring

The project includes ingestion and pipeline logging.

### Ingestion Logs

The ingestion process records:

- Source file.
- Execution status.
- Total records fetched.
- Start timestamp.
- Finish timestamp.
- Error details, if any.

Logs are stored in:

```text
logs/
├── ingestion.log
└── pipeline.log
```

The ingestion process also writes execution metadata into the PostgreSQL `ingestion_log` table.

### Pipeline Logs

The pipeline logs:

- Cleaning statistics.
- SQL execution results.
- Data quality validation results.
- Pipeline success or failure.

Kestra provides centralized workflow execution monitoring and task-level logs.

---

# Project Structure

```text
Data Engineering Project/
│
├── data/
│   └── chicago_crimes.csv
│
├── scripts/
│   ├── ingest_data.py
│   ├── ingestion_log.py
│   ├── clean_data.py
│   ├── run_pipeline.py
│   └── test_bad_data.py
│
├── sql/
│   ├── 01_create_tables.sql
│   ├── 02_load_from_staging.sql
│   ├── 03_analytical_views.sql
│   └── quality_checks.sql
│
├── flows/
│   └── main_pipeline.yml
│
├── logs/
│   ├── ingestion.log
│   └── pipeline.log
│
├── Dockerfile
├── docker-compose.yml
├── pyproject.toml
├── uv.lock
└── README.md
```

---

# Running the Project

### Start Services

```bash
docker compose up -d
```

### Access Kestra

http://localhost:8080

### Access pgAdmin

http://localhost:8085

### Stop Services

```bash
docker compose down
```

**Note:** `docker compose down` preserves persistent Docker volumes and database data. Avoid `docker compose down -v` unless you intentionally want to delete them.

---

# Project Outcome

This project demonstrates an end-to-end Data Engineering workflow, including:

- Containerized data ingestion.
- Data cleaning and transformation.
- PostgreSQL database management.
- SQL-based analytical modeling.
- Data quality validation.
- Failure testing.
- Workflow orchestration with Kestra.
- Logging and monitoring.