---
title: Capacity journal posting
description: Post work and machine center time through native Business Central posting.
---

# Manufacturing.CapacityJournal.Post

Post capacity time for work and machine centers. This message type posts only lines linked to a Released production order and an operation at the selected center, stop-time-only lines included. The history of that rule is described below.

```json
{
  "type": "Manufacturing.CapacityJournal.Post",
  "data": {
    "lines": [{"type": "workCenter", "no": "WC-01", "postingDate": "2026-12-21", "stopTime": 0.5, "stopCode": "BREAK", "prodOrderNo": "PROD-01", "operationNo": "10"}],
    "expectedCount": 1
  }
}
```

For every line, add `prodOrderNo` and `operationNo` together and use `setupTime`, `runTime`, `stopTime` and/or `scrapQuantity`. Supply `routingReferenceNo` if several routing references use that operation at the center. The operation must resolve to one production order line.

| Parameter | Rules |
| --- | --- |
| `lines` | Required nonempty array; unknown line or top-level keys are refused. |
| `lines[].type` | Required `workCenter` or `machineCenter`. |
| `lines[].no` / `systemId` | Exactly one center selector. Number: 1–20 characters; GUID: nonzero, at most 38 characters. Matching duplicates are `InvalidParameterFormat`; conflicting identifiers are `ConflictingIdentifiers`. |
| `lines[].postingDate` | Required ISO date `YYYY-MM-DD`; native BC checks General Ledger Setup and User Setup posting periods. |
| `lines[].documentNo` | Optional 1–20 characters. Omit to use a generated document number; the isolated batch has no number series. |
| `lines[].prodOrderNo` / `operationNo` | Both required. Order: 1–20 characters; operation: 1–10 characters. Order must be Released. |
| `lines[].routingReferenceNo` | Optional nonnegative integer for linked lines. |
| `lines[].setupTime`, `runTime`, `stopTime` | Optional nonnegative numbers, default 0, in the center capacity unit of measure. |
| `lines[].scrapQuantity` | Optional nonnegative number, default 0, in the production item's unit. Linked lines only. |
| `lines[].stopCode` | Existing code, 1–10 characters. Required whenever stop time is positive. |
| `expectedCount` | Required exact count of request lines. |

Every line needs a positive quantity. Every unlinked line, including stop-time-only, is `PreconditionFailed`, with the zero-based line index and guidance to send `prodOrderNo` plus `operationNo` or use `Manufacturing.ProductionJournal.Post`.

The response returns `status`, `postedLines`, `capacityEntriesPosted`, and `lines[]` with `lineIndex`, `no`, `capacityUnitOfMeasure`, `documentNo` and `postingDate`. A line combining stop time with setup/run time can create more than one native capacity entry. No output quantity is posted by this operation.

## Confirmation and permissions

`expectedCount` counts request lines. Omission returns `ConfirmationRequired`; a different count returns `ConfirmationMismatch`. Neither changes business records. Posting requires Manufacturing write access and `BIFROST MfgPost ori`; Full and Read do not confer the posting token.

Posting is irreversible and not idempotent: repeating a successful request posts again. Inspect the ledger before retrying a request whose outcome is uncertain.

## Refusals and atomicity

All lines are validated before posting. Missing, malformed, unknown, unresolved or conflicting inputs return the corresponding Foundation code and a localized `nextStep`. Blocked centers (including a machine's parent) and non-Released orders return `PreconditionFailed`. Native posting failures, including a disallowed posting date, return `BusinessCentralError`.

One temporary journal batch contains the whole request. Native posting runs with commit suppression inside the rollback boundary. A failed request leaves no new capacity, item or value entries, item registers, journal lines or journal batch. Foundation error/message logs remain as the audit record. Tests check all six business tables and inject a failure after native capacity insertion on the second line to prove rollback after posting starts.

## Native BC 29 behavior

The implementation follows Base Application 29.0.54011.55407, `MfgItemJnlPostLine.Codeunit.al`: lines 455–463 return early only for `OnlyStopTime()`; lines 480–482 and 649–653 require a production order and line for other output time; lines 703–715 require a Released order. There are no custom ledger writes or subscribers that bypass those checks. The native-first scope and fallback are authorized by [ruling 7912908731](https://github.com/businesscentralal/bc-origo-bifrost-manufacturing/issues/30#issuecomment-7912908731).

Capacity calendar calculation is tracked in #70. Central `businesscentralal/bifrost` docs PR pending for Load and Post; it is checked at the release gate.

## Authorized linked-only fallback

Two unlinked stop-time calls on worker-2 W1 tenant were refused by native posting during the first development suite. The first exact native error was:

```text
Gen. Prod. Posting Group must have a value in Item Journal Line: Journal Template Name=EE01297BA2, Journal Batch Name=EE01297BA2, Line No.=10000. It cannot be zero or empty.
```

The selector test reached the same refusal with its own temporary batch. Ruling 7912908731 point 6 instructs the builder to stop unlinked attempts and deliver linked-only posting in this case. Accordingly every otherwise valid unlinked line now returns `PreconditionFailed` before journal creation; its `nextStep` asks for `prodOrderNo` and `operationNo` or directs the caller to `Manufacturing.ProductionJournal.Post`. This records the observed path and the required fallback; it does not claim that BC can never post unlinked stop time under different setup.
