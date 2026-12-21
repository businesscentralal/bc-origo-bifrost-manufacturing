---
title: Capacity load
message-type: Manufacturing.CapacityLoad.Get
---

# Manufacturing.CapacityLoad.Get

**Direction**: Outbound (Read)
**Category**: Manufacturing

## Overview

Read effective capacity and scheduled production demand for a work or machine center.

## Request Format

```json
{"type":"Manufacturing.CapacityLoad.Get","data":{"type":"workCenter","no":"WC-01","startingDate":"2026-12-30","endingDate":"2027-01-05","periodType":"week"}}
```

| Parameter | Required | Meaning |
| --- | --- | --- |
| type | Yes | `workCenter` or `machineCenter` |
| no | Unless systemId is provided | Nonblank center number, at most 20 characters |
| systemId | Unless no is provided | Nonzero center GUID, at most 38 characters; send exactly one of no or systemId |
| startingDate | Yes | Inclusive YYYY-MM-DD date |
| endingDate | Yes | Inclusive YYYY-MM-DD date on or after startingDate |
| periodType | Yes | `day`, `week` or `month`; weeks start Monday |

## Response Format

Illustrative quantities for a center whose capacity unit is hours:

```json
{"status":"Success","type":"workCenter","no":"WC-01","systemId":"11111111-1111-1111-1111-111111111111","capacityUnitOfMeasure":"HOURS","periodType":"week","periods":[{"startingDate":"2026-12-30","endingDate":"2027-01-03","capacity":24,"allocatedQuantity":8,"availability":16,"loadPercent":33.33},{"startingDate":"2027-01-04","endingDate":"2027-01-05","capacity":16,"allocatedQuantity":0,"availability":16,"loadPercent":0}]}
```

## Response Fields

`capacity` is effective capacity. `allocatedQuantity` is native production-order need across all statuses. Both quantities and `availability` use the center capacity unit, also returned as `capacityUnitOfMeasure`. Machine centers use their parent work center unit. `loadPercent` is allocation divided by capacity, multiplied by 100 and rounded to two decimals; it is null when capacity is zero. Shortages may produce negative availability and percentages above 100. Period dates are clipped to the requested range, including partial first and last weeks or months.

## Error Response

`MissingParameter`, `InvalidParameterFormat`, `UnknownParameter`, `RecordNotFound`, `ConflictingIdentifiers`, `PermissionDenied` and `PreconditionFailed` return `status: Error`, the error code, an explanation and `nextStep`. Refusals change no business records and are recorded in Foundation's message log. A conflicting identifier pair returns ConflictingIdentifiers; a matching pair returns InvalidParameterFormat. A blocked machine center or blocked parent work center is refused. A missing calendar returns zero capacity.

## Configuration

Assign the Bifrost Read or Full role with Manufacturing access and native table read permissions. Calculate calendars and schedule orders in Business Central before interpreting load. No confirmation is needed for this read.

## Related Message Types

Use `Data.Records.Get` to find center identities and `Manufacturing.ProductionOrder.Refresh` to schedule a planned order. Calendar calculation is tracked separately in issue #70. Capacity journal posting is outside this slice.
