# Data governance and POPIA: grants, publication, audit, change control, deletion

## Controls
- Grants: least privilege by role, granted by a named owner, reviewed on a schedule, every
  grant and revocation recorded; no shared accounts.
- Publication control: an approver signs off before data or a report reaches a wider
  audience; each published item has an owner, a classification and a withdrawal path.
- Audit trail: who did what to which record, when and from where; append-only; it holds
  identifiers, not the personal information itself.
- Change control: schema, pipeline, model and report changes are versioned, reviewed,
  approved and reversible.
- Deletion log: what was deleted, why (legal basis or data subject request), by whom and
  when, without keeping the deleted data.

## POPIA (Protection of Personal Information Act, South Africa)
- Eight conditions for lawful processing: accountability, processing limitation, purpose
  specification, further processing limitation, information quality, openness, security
  safeguards, data subject participation.
- Special personal information (s26) and children's information (s34) need extra grounds.
- Security compromises are notified to the Information Regulator and data subjects (s22).
- Transfers outside South Africa need an adequate basis (s72).
- Every responsible party has an Information Officer.
- Minimise first: personal information that is never collected needs no control.
- This is guidance for design, not legal advice; legal questions go to the operator.

## Source
- Information Regulator (South Africa): https://inforegulator.org.za/
