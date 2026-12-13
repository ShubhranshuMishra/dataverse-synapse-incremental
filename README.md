# Incremental Dataverse ingestion into Azure SQL

A Dynamics 365 account can be renamed, deleted or delivered twice. This example keeps a reporting table current when changes arrive out of order. Run the synthetic example with Python, then use the same CSVs to try the Synapse pipeline in a test environment.

```mermaid
flowchart LR
    D[Dataverse] -->|Synapse Link| L[ADLS Gen2]
    L -->|CSV folders| V[Serverless SQL view]
    L -->|model.json| P[Synapse Pipeline]
    V -->|Copy| S[Azure SQL staging]
    P -->|Orchestrate| S
    S -->|Transactional apply| A[Account state]
    A -->|Hide deleted rows| R[Current accounts]
```

## Run locally

Python 3.9 or later and Git are sufficient. SQLite runs in memory. No cloud account or packages are required.

```sh
git clone https://github.com/ShubhranshuMishra/dataverse-synapse-incremental.git
cd dataverse-synapse-incremental
python3 demo.py
python3 -m unittest discover -s tests -v
```

| Account | Snapshot | Next folder | Visible after replay |
| --- | --- | --- | --- |
| A | Aster, v10 | Renamed to Aster, Ltd at v12 | Aster, Ltd |
| B | Birch, v11 | Deleted at v13 | No |
| C | Absent | Created at v14 | Cedar |

Compare the last two rows printed by the demo with [expected.csv](samples/expected.csv). The tests exercise the local reference implementation and inspect the Synapse JSON. Azure execution requires the separate checks below.

## How a run works

Pass a single **completed, immutable folder name** as the pipeline's `batch` parameter. The pipeline skips folders without account CSVs. It checks column order and types in model.json, then copies the selected folder through a [serverless SQL view](sql/serverless/accounts.sql). Each staged row carries the pipeline run ID.

[The apply procedure](sql/azure_sql/setup.sql) serializes writers, rejects conflicting versions and keeps the highest version per account. A deletion preserves the ID and version so older updates cannot bring the account back. The transaction commits the state and completion record together. Retry a failed folder with a new run. Replaying a completed folder discards the duplicate staged rows. A failed copy can leave isolated staging rows. Remove those by run ID only after confirming the run has stopped.

## Try it in Azure

Use isolated test resources. Storage, pipeline runs and serverless queries can incur charges.

1. Upload the two timestamp folders under [samples](samples) directly into an ADLS Gen2 container. Preserve each folder's model.json and account/part.csv. Keep expected.csv outside the container.
2. Run [setup.sql](sql/azure_sql/setup.sql) once in a new Azure SQL database. In a separate disposable database with the same setup, run [integration.sql](tests/integration.sql) to exercise the stored procedure. It writes test rows and should print `Account integration checks passed`.
3. In a user database on the Synapse serverless endpoint, replace STORAGE and CONTAINER in [accounts.sql](sql/serverless/accounts.sql) and run it. Confirm the view returns five rows across the two folders.
4. Give the workspace managed identity Storage Blob Data Reader on the test container. Configure network access to both endpoints. As an Entra administrator, create a contained user for the workspace in both databases. Substitute the actual identity name below.

```sql
-- In each database
CREATE USER [WORKSPACE] FROM EXTERNAL PROVIDER;

-- Serverless database only
GRANT SELECT ON dbo.account_changes TO [WORKSPACE];
GRANT ADMINISTER DATABASE BULK OPERATIONS TO [WORKSPACE];

-- Azure SQL target only
GRANT INSERT, SELECT ON dbo.account_stage TO [WORKSPACE];
GRANT EXECUTE ON dbo.check_model TO [WORKSPACE];
GRANT EXECUTE ON dbo.apply_accounts TO [WORKSPACE];
```

5. In a working copy, replace STORAGE in the lake linked service and CONTAINER in both lake datasets. Replace WORKSPACE, SERVER and each DATABASE in the SQL linked services. Use the same storage location as the external data source. Keep credentials out of Git.
6. In a dedicated Synapse Studio development workspace, use a Git working branch with [synapse](synapse) as its root folder, or recreate the linked services, datasets and pipeline in that order using their JSON definitions. Test all three connections and validate the artifacts before debugging. Leave triggers off.
7. Debug `load_accounts` with `2026-04-18T100000Z`, then `2026-04-18T101000Z`. Repeat the first run. The following queries should return Aster, Ltd and Cedar, plus exactly two completed batches.

```sql
SELECT account_id, account_name, version_number FROM dbo.current_accounts ORDER BY account_id;
SELECT batch, finished_at FROM dbo.completed ORDER BY batch;
```

## Adapting a real export

Follow Microsoft's [incremental folder setup](https://learn.microsoft.com/en-us/power-apps/maker/data-platform/azure-synapse-incremental-updates). Enable incremental updates on the storage profile and leave direct Synapse workspace linking unchecked. The workspace reads storage separately. Use the actual folder name from storage. The sample names are shortened for filesystem compatibility.

The headerless fixture is a reduced teaching schema. Real exports usually contain more fields. Inspect the account entity in the folder's model.json before using real data.

| CSV position | Sample attribute | SQL meaning |
| --- | --- | --- |
| 1 | Id | Account GUID |
| 2 | name | Display name, optional for deletes |
| 3 | versionnumber | Increasing integer per account |
| 4 | IsDelete | true for deletion, false or empty for a live row |

Update the view ordinals, dbo.check_model and the local FIELDS contract together. Confirm that deletes carry a reliable version. The example assumes one source and one table, a model file within Lookup size limits, and immutable completed batches. It does not schedule folder discovery. Restrict pipeline invocation to trusted operators.

If CheckModel fails, compare the export's attribute names, types and order. If Stage fails, check identity grants and query the view for the exact folder. If Apply fails, inspect the staged run for bad versions or conflicting records before retrying.

## References

The design follows the incremental ingestion segment of the [Microsoft Dynamics 365 TechTalk](https://www.youtube.com/watch?v=tsgj1wDb7-k&t=485s). Microsoft documents [folder filtering with filepath](https://learn.microsoft.com/en-us/azure/synapse-analytics/sql/query-specific-files), [Get Metadata](https://learn.microsoft.com/en-us/azure/data-factory/control-flow-get-metadata-activity) and the [Azure SQL connector](https://learn.microsoft.com/en-us/azure/data-factory/connector-azure-sql-database).
