# Policy: Downloadable Attachment Delivery

## Rules
1. Attach requested final files and required review artifacts to the task's completion comment as **downloadable attachments**.
2. A runtime-local path or `file://` link is **not** a delivered artifact.
3. Do not automatically attach temporary files, raw logs, credentials, or unrelated working data.
4. Identify the final deliverables unambiguously in the task record.
5. Attachments and archived files must contain the **same delivered content** and use the **same final versioned filenames**.
6. If attachment delivery fails, report the failure and keep delivery marked pending.
7. Text-only tasks do not require an artificial file attachment.
8. Report production, attachment delivery, Drive archival, and GitHub backup status separately whenever any stage remains pending or failed. Never claim complete delivery without verification.

## Deterministic Hook Coverage
- `core/hooks/on-task-stop.sh` scans `$TASK_DIR` to block leaked `.env`, private keys, or live tokens before completion.
