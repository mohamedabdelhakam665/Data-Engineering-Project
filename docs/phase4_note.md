# Phase 4 – Orchestration Summary

## 1. Overview

This phase focuses on orchestrating the Chicago Crimes Data Engineering Pipeline using **Kestra**.

Kestra manages the execution of the pipeline tasks, coordinates Python scripts and SQL transformations, and monitors the execution status of each task.

The workflow automates the complete ETL process:

**Ingestion → Cleaning → Loading → Data Quality Checks**

---

## 2. Flow Task Sequence

The main workflow is defined in:

`flows/main_pipeline.yml`

It contains the following tasks:

| Task | Description |
|---|---|
| `ingestion` | Extracts Chicago Crimes data from the CSV file and loads it into PostgreSQL. |
| `cleaning` | Executes Python cleaning operations and creates the staging table. |
| `loading` | Executes SQL scripts to create and populate analytical tables and views. |
| `quality_checks` | Runs SQL validation rules to check data integrity and consistency. |
| `bad_data_test` | Optional task used to inject invalid data and demonstrate failure detection. |

### Execution Sequence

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

The `bad_data_test` task is conditional and runs only when the `simulate_failure` input is set to `true`.

---

## 3. Triggers and Scheduling

The workflow includes a scheduled trigger configured in Kestra.

**Schedule Configuration:**

- Trigger type: Schedule
- Cron expression: `*/2 * * * *`
- Timezone: `Africa/Cairo`
- Execution interval: Every 2 minutes

The scheduled trigger automatically starts the workflow according to the configured schedule.

The workflow also uses concurrency control:

- Maximum concurrent executions: 1
- Behavior: QUEUE

This ensures that only one execution runs at a time, while additional executions wait in the queue.

---

## 4. How Kestra Connects to PostgreSQL and Python

Kestra orchestrates the pipeline through Docker containers using the `io.kestra.plugin.docker.Run` task.

### 4.1 Docker Image

All pipeline tasks use the same custom Docker image:

`chicago_crimes_ingest:v001`

The image contains:

- Python 3.13
- Project dependencies
- Python scripts
- Chicago Crimes dataset
- SQL transformation and validation files

The Docker image provides a consistent execution environment for every task.

### 4.2 PostgreSQL Connection

The PostgreSQL database runs in a Docker container named by the Compose service `pgdatabase`.

Kestra's Docker tasks connect to PostgreSQL through the shared Docker network:

`dataengineeringproject_default`

The database connection uses:

- Host: `pgdatabase`
- Port: `5432`
- Database: `chicago_crimes`
- Username: `root`

For cleaning, loading, and quality-check tasks, the PostgreSQL hostname is provided through the environment variable:

`PG_HOST=pgdatabase`

The Python scripts use SQLAlchemy and psycopg to establish database connections.

### 4.3 Python Execution

Kestra executes Python scripts inside the Docker image.

The main scripts are:

| Script | Responsibility |
|---|---|
| `ingest_data.py` | Extracts CSV data and loads the raw table. |
| `clean_data.py` | Cleans and validates raw records. |
| `run_pipeline.py` | Controls cleaning, loading, and quality-check execution. |
| `test_bad_data.py` | Tests the quality checks using intentionally invalid data. |

The SQL scripts are executed by `run_pipeline.py` during the loading and validation stages.

---

## 5. Idempotency Strategy

Idempotency is important in data pipelines because workflows may be executed repeatedly due to scheduled runs, retries, or manual execution.

The project uses several mechanisms to reduce duplicate records and maintain consistent processing.

### 5.1 Raw Data Ingestion

The ingestion process loads the raw CSV data into PostgreSQL using:

`if_exists="replace"`

This replaces the existing raw table instead of appending another copy of the same CSV records on every execution.

### 5.2 Data Cleaning

The cleaning process removes duplicate records using a combination of:

- `case_number`
- `crime_date`
- `iucr`

The following operation is used:

```python
df.drop_duplicates(
    subset=["case_number", "crime_date", "iucr"],
    keep="first"
)
```

This prevents duplicate records with the same identifying values from passing into the staging table.

### 5.3 Staging Table

The staging table is recreated during each cleaning execution using:

```python
df.to_sql(
    "stg_crimes",
    engine,
    schema="clean",
    if_exists="replace",
    index=False,
    chunksize=10000
)
```

This avoids accumulating duplicate staging records across repeated cleaning executions.

### 5.4 Analytical Loading

The analytical loading process executes SQL scripts to create tables and populate the fact and dimension tables.

The SQL loading scripts should maintain consistent results across repeated executions through appropriate duplicate-handling logic, such as unique constraints and conflict handling.

**Note:** The final idempotency guarantee for the analytical tables depends on the actual implementation of the SQL loading scripts.

### Summary

| Pipeline Stage | Idempotency Mechanism |
|---|---|
| Ingestion | Replace existing raw table |
| Cleaning | Remove duplicates using business key columns |
| Staging | Replace existing staging table |
| Analytical Loading | Depends on SQL duplicate-handling and table constraints |

---

## 6. Failure Testing and Error Handling

The workflow includes an optional failure-testing mechanism controlled by the Boolean input:

`simulate_failure`

When enabled, the `bad_data_test` task inserts an intentionally invalid record into the analytical fact table.

The test introduces invalid values, including:

- Ward outside the valid range.
- Future crime date.
- Invalid geographic coordinates.

The quality-check process detects these issues and reports failed validation rules.

After the test, the inserted test record is deleted.

### Expected Behavior

- Normal execution: All pipeline tasks should complete successfully.
- Failure simulation: The quality checks should detect invalid records and return a failure status.

This demonstrates that the pipeline can identify data quality problems rather than silently accepting invalid records.

---

## 7. Logging and Monitoring

The project uses Python logging and Kestra execution monitoring.

### Application Logs

The project maintains:

- `logs/ingestion.log`
- `logs/pipeline.log`

The ingestion process records:

- Source file.
- Execution status.
- Total records fetched.
- Start timestamp.
- Finish timestamp.
- Error details.

Ingestion metadata is also stored in the PostgreSQL `ingestion_log` table.

### Kestra Monitoring

Kestra provides:

- Workflow execution history.
- Task-level execution status.
- Execution duration.
- Standard output and error logs.
- Failed task identification.

This makes it easier to monitor pipeline behavior and troubleshoot execution failures.

---

## 8. Execution Evidence

The following screenshots document the workflow execution and failure-testing behavior.

### 8.1 Successful Pipeline Execution

**Screenshot:** `docs/images/successful_execution.png`

This screenshot should show the successful execution topology, including:

- Ingestion – Success
- Cleaning – Success
- Loading – Success
- Quality Checks – Success

### 8.2 Failed-Step Logs

**Screenshot:** `docs/images/failed_step_logs.png`

This screenshot demonstrates the failure-testing process.

It should show the failed quality-check rules, including:

- `ward_out_of_range`
- `lat_lon_out_of_range`
- `future_dates`

The failure is intentional and confirms that the validation system detects invalid data.

---

## 9. Conclusion

Kestra provides centralized orchestration for the Chicago Crimes Data Engineering Pipeline.

By combining Docker, Python, PostgreSQL, and SQL, the workflow automates data ingestion, cleaning, analytical loading, and data quality validation.

The project also demonstrates:

- Scheduled workflow execution.
- Containerized task execution.
- PostgreSQL integration.
- Duplicate handling and repeatable processing.
- Data quality failure detection.
- Logging and execution monitoring.

The result is an automated and monitored end-to-end data engineering pipeline.