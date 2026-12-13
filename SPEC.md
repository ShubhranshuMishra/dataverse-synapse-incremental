# Incremental Dataverse ingestion into Azure SQL

## Objective
Give a data engineer a reproducible example of keeping one Azure SQL account table current from Dynamics 365 changes. Use a separate public GitHub repository named `dataverse-synapse-incremental` under ShubhranshuMishra. Use synthetic data for all examples.

## Data contract
Azure Synapse Link for Dataverse exports the initial account snapshot and subsequent changes as timestamped CSV folders in ADLS Gen2. Configure an incremental profile without direct workspace linking. A separate Synapse workspace reads storage through serverless SQL. Synapse Pipelines orchestrates loading into Azure SQL Database, where T-SQL applies changes and records completed batches. Document the mapping from model.json to the example fields, including record ID, name, version and deletion flag. Reject incompatible schemas before applying changes.

## Acceptance criteria
- Starting with accounts A and B, a batch updating A, deleting B and inserting C produces exactly updated A and C.
- Repeating the batch, delivering older versions or replaying a deleted record at its old version cannot change that result. Retain the last applied version for deleted keys.
- An empty folder does not fail ingestion. A failed batch leaves the target and completion record unchanged. Retrying corrected data succeeds.
- Include importable Synapse artifacts, SQL scripts, synthetic fixtures, expected outputs and setup instructions with permissions, configuration and troubleshooting. Separate local evidence from cloud verification.

## Project structure and conventions
Use synapse/ for pipeline, dataset and linked service JSON, sql/serverless/ for lake views, sql/azure_sql/ for target objects, samples/ for timestamped fixtures, tests/ for checks and README.md for setup. Use schema-qualified SQL, explicit columns and snake_case names, for example
```sql
SELECT account_id, account_name FROM dbo.current_accounts ORDER BY account_id;
```

## Verification commands
Run from the repository root with Python 3 and the standard library.
```sh
python3 -m unittest discover -s tests -v
git diff --check
```
Test fixture outcomes, replay, stale versions, empty folders, failure recovery and artifact references locally. Include a separate Azure SQL integration test for the actual stored procedure and a documented Synapse smoke test. Local tests alone cannot certify Azure execution.

## Boundaries
Always use synthetic rows, parameterized environment settings and managed identity where supported. Ask before public release, provisioning resources or running against a live tenant. Never commit credentials or customer exports. Defer multi-table automation, Power BI and infrastructure provisioning to keep the example focused on incremental ingestion.

## References
- [Microsoft TechTalk, demo at 08:05](https://community.dynamics.com/blogs/post/?postid=25d3d3e3-008f-ee11-8179-000d3a55bcf1)
- [Synapse Link incremental folder configuration](https://learn.microsoft.com/en-us/power-apps/maker/data-platform/azure-synapse-incremental-updates)
