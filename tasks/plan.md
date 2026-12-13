# Dataverse account ingestion

One pipeline run processes a supplied, completed timestamp folder. This makes retries explicit and keeps scheduling outside the demo. Use synthetic account CSVs and matching model metadata. Compare metadata with the configured layout before reading by ordinal. A separate serverless SQL view exposes the folder and change fields. Synapse copies the selected rows into Azure SQL staging under a unique run ID. A transaction validates the batch, resolves the newest version per account and records completion together with the changes. A view hides deleted rows while preserving their versions.

## Build order and checks
1. Establish the sample contract and run a local reference load. Verify the initial two accounts and the final two accounts by value.
2. Implement the Azure SQL apply procedure and integration assertions. Verify rollback, retries, stale rows and conflicting versions in the local model. Record live SQL testing separately.
3. Build the serverless projection and connection artifacts. This work can proceed independently of step 2 after step 1. Check field positions and dataset references.
4. Connect steps 2 and 3 in a pipeline. Verify empty-folder handling, metadata checks, run isolation and success dependencies.
5. Document setup and run all local tests. Review the Git diff for credentials. Publish only to the agreed repository and verify the remote contents.

## Risks
- Source schemas vary. Supply a four-field teaching layout, fail closed on mismatches and document how to adapt it.
- Replays or overlapping runs can corrupt state. Serialize writes and persist versions for deleted keys. Reject contradictory changes at the same version.
- A partial copy must never reach current accounts. Isolate staged rows by run and apply only after copy succeeds.
- Local tests cannot establish Azure compatibility. Supply a separate cloud smoke test and identify unexecuted checks.
