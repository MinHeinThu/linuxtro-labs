# Incident Ticket — CLI Smoke Test

**Symptom:** The readiness marker file under `/var/tmp/lt_smoke_test/workspace/` is reporting a broken state.
**Acceptance Criteria:**
- `/var/tmp/lt_smoke_test/workspace/ready.txt` exists
- Its content is `OK` (and does not contain `BROKEN`)
