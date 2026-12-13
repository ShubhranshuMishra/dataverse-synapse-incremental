# Implementation checklist

Run `python3 -m unittest discover -s tests -v` at each checkpoint.

- [x] 1. Create samples/model.json, two timestamped CSVs, samples/expected.csv and tests/test_accounts.py. No dependencies. Verify A and B become updated A and C.
- [x] 2. Add sql/azure_sql/setup.sql and tests/integration.sql. Extend tests/test_accounts.py after task 1. Verify stale rows, deletes, atomic rollback and corrected retry. Run integration assertions only in an authorized test database.
- [x] Checkpoint after 2. Review local test results and SQL transaction boundaries.
- [x] 3. After 1, create sql/serverless/accounts.sql, two SQL linked services and two datasets under synapse/. Check the projection against the fixture and resolve dataset connections.
- [x] 4. After 2 and 3, add lake linked service and datasets, pipeline JSON and tests/test_pipeline.py. Verify empty inputs skip copy, mismatched schemas fail, and only successful copies proceed to apply.
- [x] Checkpoint after 4. Run all tests and inspect every pipeline reference.
- [x] 5. After 4, write README.md and .gitignore. Reproduce the local demo, run git diff --check and inspect tracked files. Check the tracked files against the release tree.
