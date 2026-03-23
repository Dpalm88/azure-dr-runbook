# Restore Test Log

Record the results of every quarterly DR test and any unplanned recovery events here.
This file is the audit trail for backup/recovery compliance.

---

## Test Template

Copy this block for each new test entry.

```
---
### YYYY-MM-DD — [Planned Test | Incident Recovery]

**Tester:** Dave Palm
**Recovery point used:** YYYY-MM-DD HH:MM UTC
**Recovery point age at test time:** X.X hours
**Restore type:** Restore Disks / Full VM Restore

**Checklist:**
- [ ] Backup triggered successfully
- [ ] Recovery point visible in vault
- [ ] Restore job completed without errors
- [ ] Restored disk attached to test VM
- [ ] Test VM booted successfully
- [ ] RDP access confirmed
- [ ] Data integrity spot-check passed
- [ ] Test VM and restored disks cleaned up

**RTO achieved:** X hours Y minutes
**RPO achieved:** X hours (age of recovery point used)

**Notes:**
(Any issues, observations, or follow-up items)
```

---

## Test History

*(No tests recorded yet — run your first test and document it here)*
