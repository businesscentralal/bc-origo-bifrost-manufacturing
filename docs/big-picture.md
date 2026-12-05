# Bifrost Manufacturing: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Makes manufacturing callable from outside Business Central: production orders, production BOMs, routings, work and
machine centers, output and consumption (README).

## In scope
- Production orders and their lifecycle: create (also from demand), refresh, replan, reschedule, change status, check
  and finish, reopen, statistics, component availability.
- Production journal: get, preview, post; output and consumption reversal.
- Production BOM and routing maintenance: set status (certify), copy version, where-used, exchange item.
- The supported message types are listed in `README.md` and `app/src/**/*MsgType.EnumExt.al`; work on them is in scope
  and needs no scope decision.
- Anything beyond those operations is a scope expansion and needs a Gunnar decision link.

## Out of scope
- Planning, capacity journal, standard cost and the rest, frozen until Gunnar picks them. UNVERIFIED (from architect memory, 31.10.2026).

## Neighbours and ownership
- Depends on Foundation 28.0.16.1 (app.json). Item and inventory operations stay in Bifrost Inventory.

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| `application` floor 28.2.0.0 (Reopen needs a 28.1 event and a 28.2 field; exception to 28.0.0.0) | 26.11.2026 | Gunnar, issue #44; `CHANGELOG.md` 28.0.0.0; `app/app.json` |
| Own posting gate and permission sets for output/consumption posting; preview never gated | 29.09.2026 | UNVERIFIED (memory) |
| Posting always commits; `irreversible` only for posting | 13.10 / 21.11.2026 | UNVERIFIED (memory) |
| Three-part names `Domain.Entity.Action` | 16.10.2026 | `.claude/CLAUDE.md` Naming Rules |
| New message types need Gunnar's decision | 06.11.2026 | UNVERIFIED (memory) |

## Current direction and sequencing
- First AppSource release 28.0.0.0 dated 30.11.2026 (`CHANGELOG.md`, `README.md`). The public-docs "coming soon" badge
  is not release evidence; GitHub release, AppSource availability and the docs badge are tracked separately.
- New message types beyond the supported set wait for Gunnar's confirmation.

## A story here must always state
1. That the work is inside the supported scope above (or a Gunnar decision link for a scope expansion).
2. Affected message types with effect and commit behaviour; whether any is new (Gunnar decision link).
3. Posting gate and permission sets touched.
4. Whether it needs a BC version above 28.2.
