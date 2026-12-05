# Bifrost Manufacturing: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Makes manufacturing callable from outside Business Central: production orders, production BOMs, routings, work and
machine centers, output and consumption (README).

## In scope
- The production order lifecycle only: create/refresh, change status/finish, output and consumption posting,
  BOM/routing certify. UNVERIFIED (from architect memory, 31.10.2026, card d-20261031-manufacturing-scope).

## Out of scope
- Planning, capacity journal, standard cost and the rest, frozen until Gunnar picks them. UNVERIFIED (from architect memory, 31.10.2026).

## Neighbours and ownership
- Depends on Foundation 28.0.16.1 (app.json). Item and inventory operations stay in Bifrost Inventory.

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| `application` floor 28.2.0.0 (Reopen needs a 28.1 event and a 28.2 field; exception to 28.0.0.0) | 26.11.2026 | app.json (verified); decision UNVERIFIED (memory, mfg#44) |
| Own posting gate and permission sets for output/consumption posting; preview never gated | 29.09.2026 | UNVERIFIED (memory) |
| Posting always commits; `irreversible` only for posting | 13.10 / 21.11.2026 | UNVERIFIED (memory) |
| Three-part names; new types need Gunnar's decision | 16.10 / 06.11.2026 | UNVERIFIED in this repo |

## Current direction and sequencing
- Not yet released ("coming soon" on the public docs data). First release only with message types Gunnar confirmed.
  UNVERIFIED (from architect memory, 24.11.2026).

## A story here must always state
1. That the work is inside the production order lifecycle scope (or a Gunnar decision link widening it).
2. Affected message types with effect and commit behaviour; whether any is new (Gunnar decision link).
3. Posting gate and permission sets touched.
4. Whether it needs a BC version above 28.2.
