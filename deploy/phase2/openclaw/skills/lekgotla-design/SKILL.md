---
name: lekgotla-design
description: Turn a brief, RFP or tender terms of reference into a system design with a security and POPIA audit, using the Lekgotla design team. Use when the owner asks to design, architect or security-review a system.
---

# Lekgotla design

Lekgotla is the owner's design team: a designer and a security auditor that
revise a design until it passes, then return the architecture, the API spec and
the audit. You reach it through the `lekgotla_design` tool.

## Before calling the tool

1. **Confirm with the owner first.** Say it takes several minutes and costs a
   few US cents, and ask "Run it?". Call the tool only after a clear yes.
2. **Write the brief** (20-20,000 characters): what the system must do, who uses
   it, scale, and constraints such as POPIA or a deadline. If the owner sent a
   tender or ToR, summarise its scope and requirements; keep the requirement
   wording, drop the boilerplate.
3. **No personal data.** Remove names, phone numbers, emails and ID numbers of
   real people before sending. Organisation names and public tender details are
   fine.

## After the tool returns

Reply in this order, briefly:

1. Approved or not, and how many revision rounds.
2. The top 3 audit findings in plain words (severity and the fix).
3. Offer: "Want the full architecture, or the full audit?" Send either only on
   request, split into short messages.

If the tool returns an error about the token, tell the owner the Lekgotla token
needs renewing (`./phase2.sh token` on the server). Never retry more than once.
