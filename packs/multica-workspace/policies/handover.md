# Policy: Actionable Handovers & Human Escalation

## Agent-to-Agent Handover Note
Use a Handover Note **only** when transferring work to another agent. Include all 9 fields (write `none` where applicable):

```text
Task / goal:
Status: done / partial / blocked
Completed work:
Deliverables: exact reachable attachments or links
Remaining work:
Next action and responsible agent:
Missing inputs or authorization:
Blockers and relevant caveats:
Task directory and runtime (when local files are relevant):
```

### Handover Rules
- Reference the exact current issue or completion comment when it already contains deliverable selection and supporting info. Do not maintain a second conflicting inventory.
- Receiving agent must read the handover, check current task instructions and holds, and verify deliverables needed for its next action. Do not repeat verified completed work.
- If required evidence is missing, unreachable, or contradictory, pause the affected action and request clarification. Continue unrelated authorized work when possible.
- **Dispatch confirmation**: A Handover Note alone is not proof of dispatch—confirm actual assignment or queueing through a supported mechanism before ending the turn.

## Waiting for a Human
- Do **not** use a Handover Note for human questions or approvals.
- Provide a short status and a numbered **"Needed from you"** list, stating what each response will unblock.
