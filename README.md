# Bifröst Manufacturing

**App name:** Bifrost Manufacturing
**Publisher:** Origo — **Version:** 28.0.0.0 — **Target:** Cloud (BC 28.2, runtime 17.0)
**App ID:** `bd08a710-8845-4316-a53b-afd28f21f75a` — **Test app ID:** `564eea9a-e27b-4358-bbae-28d380268382`
**Object ID range:** 10077035–10077134 and 10077455–10077484 (tests 97600–97699) — **Namespace:** `Origo.Bifrost.Manufacturing`

Bifrost Manufacturing will make the manufacturing area of Business Central callable from outside Business Central
through Bifröst message types: production orders, production BOMs, routings, work and machine centers, and output and
consumption, so an agent can operate it end to end. It is built on the same basis as
[Bifrost Subscription Billing](https://github.com/businesscentralal/bc-origo-bifrost-subscription-billing).

**Microsoft source:** <https://github.com/microsoft/BCApps/tree/main/src/Layers/W1/BaseApp/Manufacturing> (manufacturing is part of the Base Application)

**Setup status:** Bifrost Manufacturing reports its own setup state to Foundation's `Help.Apps.Get` (ready, steps and next step from the Business Central Manufacturing Setup: production order number series and Show Capacity In).

**Status:** production order creation, status changes, journal posting, reversals and BOM/routing operations are implemented.

`Manufacturing.ProductionOrder.Create` creates a Planned or FirmPlanned item order using the configured number series. Call `Manufacturing.ProductionOrder.Refresh` to calculate lines, routing and components. Refresh refuses Released and Finished orders; it never posts. Create preserves the caller transaction under Omit Commit. Refresh always commits because the native BC report commits internally; it refuses Omit Commit with `PreconditionFailed` before any write. Run Refresh as a separate committing operation.

`Manufacturing.ProductionOrder.Replan` recalculates routing, capacity and component dates for one firm planned or released order at no levels. It commits and needs `expectedCount` 1. One level and all levels are refused and no production order is deleted. `Manufacturing.ProductionOrder.Reschedule` moves the due date or the starting date-time of that order, or of one of its lines, then recalculates the same dates. It commits and does not take `expectedCount`. Planned and simulated orders are told to use Refresh. Finished orders, posted output or consumption, and Omit Commit are refused before any change.

`Manufacturing.ProductionOrder.Reopen` moves a Finished order back to Released once, using the standard BC routine. The caller needs Manufacturing write access and `BIFROST MfgPost ori`. The effect is `write`: no confirmation preview is required, and legacy `expectedCount` is accepted and ignored. Every line needs posted output, and no order value entry may predate the Earliest Allowed Valuation Date. The call commits, including under Omit Commit, and posts no ledger entries. Use the returned Released order `systemId` (the move assigns a new one) for journal posting, CheckFinish and Finish. Subcontracting WIP is reopened separately through `Subcontracting.WIPLedger.Reopen`.

`Manufacturing.Output.Reverse` and `Manufacturing.Consumption.Reverse` correct whole posted entries of a Released production order. Send the order number and selected entry numbers, preview without `expectedCount`, then confirm the exact selected count. Correcting entries retain the original date, dimensions and tracking; originals remain. Output also handles capacity entries: on an intermediate operation, and on the last operation when the entry has no output (setup, run, stop or scrap time posted alone). Last-operation capacity with output is corrected through its output item entry. Both operations need Manufacturing write access and `BIFROST MfgPost ori`; a refusal rolls back the complete selection. Partial quantities and Omit Commit are refused. In Icelandic (1039), reversal refusals and confirmations name item or capacity entries (`vöru- eða afkastafærsla`), rather than G/L entries. Scheduling catalogue and selection descriptions use `útgefinnar`; help chapters remain English.

`Manufacturing.WhereUsed.Get` finds the owning assemblies that use an item or production BOM, with date-effective versions, native traversal levels and multiplied quantities. Send `type` (`item` or `productionBOM`), `no`, and optionally `calculationDate` and `multiLevel` (defaults to true). A read role is sufficient. Native levels include both item and BOM nodes; a BOM with no owning item has no assembly result. `Manufacturing.ProductionBOM.ExchangeItem` previews the number of new versions, then replaces the component in new versions only after `expectedCount` confirms that count. It requires Manufacturing write access. The native processing-only report is configured through XML using source variable names; its certification commits are suppressed until the batch succeeds. Existing headers, versions and lines stay unchanged. Exchange refuses Omit Commit before writing, so it runs as a separate committing operation.

`Manufacturing.ProductionJournal.PreviewPost` is an **Outbound** operation with effect `read`. Call it through the outbound read path. It simulates posting and rolls back all journal lines and ledger entries. This changes the caller contract from the first release: callers using the inbound path must switch to outbound. It remains chargeable.

`Manufacturing.ProductionOrder.Print` returns one shop-floor document of a production order as a PDF: `jobCard`, `materialRequisition`, `shortageList` or `pickingList`. The effect is `read`; the call goes through the outbound read path and every change a report makes is rolled back. The first three use the first report on the page Report Selection - Production, with its layout; the picking list always uses the standard report. Send `no`, `document` and optionally `status`, `languageCode` and `output` (`inline` or `staged`). The caller needs one of the permission sets `BIFROST Read ori`, `BIFROST Full ori` or `BIFROST Mfg ori`, and a Business Central role that can read production orders and run the report; without it the answer is `PermissionDenied`.

Use `describe_message_type` for parameter, response, error and workflow chapters. Ordinary field reads and edits remain with `Data.Records.Get` and `Data.Records.Set`.

---

## Object ranges

| Object | Range |
| --- | --- |
| App (`app/`) | 10077035-10077134, 10077455-10077484 |
| Test app (`test/`) | 97600-97699 |

---

## Allocated objects

| Id | Object | Name |
| --- | --- | --- |
| 10077455 | codeunit | Prod Order Print Impl ori (enum value 10077455, Manufacturing.ProductionOrder.Print) |
| 10077455 | enum | Prod Order Print Outcome ori |
| 10077456 | enumextension | Mfg Print MsgType ori |
| 10077457 | codeunit | Prod Order Print Request ori |
| 10077458 | codeunit | Prod Order Print Render ori |
| 10077459 | codeunit | Prod Order Print Contract ori |
| 10077460 | codeunit | Prod Order Print Layout ori |
| 97699 | codeunit (test) | Mfg Print Tests ori |
| 97612 | codeunit (test) | Mfg Print Perm Tests ori |
| 97603 | codeunit (test fixture) | Mfg Print Fixture ori |
| 97609 | codeunit (test subscriber) | Mfg Print Capture ori |
| 97600 | table (test MCP fixture) | Mfg Print MCP Fixture ori |
| 97600 | permissionset (test) | Mfg PrtRun Tst ori |
| 97601 | permissionset (test) | Mfg PrtOrd Tst ori |
| 97600 | report (test) | Mfg Print Commit Tst ori |
| 97601 | report (test) | Mfg Print Fail Tst ori |
| 97602 | report (test) | Mfg Print Excel Tst ori |
| 97603 | report (test) | Mfg Print Item Tst ori |
| 97604 | report (test) | Mfg Print Language Tst ori |
| 97605 | report (test) | Mfg Print Dialog Tst ori |
| 97606 | report (test) | Mfg Print Empty Tst ori |
| 10077132 | codeunit | Mfg Capacity Calc Impl ori (enum value 10077132, Manufacturing.CapacityCalendar.Calculate) |
| 10077133 | codeunit | Mfg Capacity Calc Contract ori |
| 10077134 | codeunit | Mfg Capacity Calc Proc ori |
| 97677 | codeunit (test) | Mfg Capacity Calc Tests ori |
| 10077128 | codeunit | Mfg Capacity Post Impl ori (enum value 10077128, Manufacturing.CapacityJournal.Post) |
| 10077129 | codeunit | Mfg Capacity Post Request ori |
| 10077130 | codeunit | Mfg Capacity Post Proc ori |
| 10077131 | codeunit | Mfg Capacity Post Contract ori |
| 97674 | codeunit (test) | Mfg Capacity Post Tests ori |
| 97675 | codeunit (test fault) | Mfg Capacity Post Fault ori |
| 10077123 | codeunit | Mfg Capacity Load Impl ori (enum value 10077123, Manufacturing.CapacityLoad.Get) |
| 10077124 | codeunit | Mfg Capacity Request ori |
| 10077125 | codeunit | Mfg Capacity Load Calc ori |
| 10077126 | enumextension | Mfg Capacity MsgType ori |
| 10077127 | codeunit | Mfg Capacity Contract ori |
| 97658 | codeunit (test) | Mfg Capacity Tests ori |
| 97659 | codeunit (test fixture) | Mfg Capacity Test Lib ori |
| 97670 | permissionset (test) | Mfg Cap NoGrant ori |
| 97673 | table (test MCP fixture) | Mfg Capacity MCP Fixture ori |
| 10077118 | codeunit | Mfg Planning Impl ori (enum value 10077118, Manufacturing.PlanningWorksheet.CarryOut) |
| 10077119 | codeunit | Mfg Planning Plan ori |
| 10077120 | codeunit | Mfg Planning Proc ori |
| 10077121 | codeunit | Mfg Planning Contract ori |
| 10077122 | enumextension | Mfg Planning MsgType ori |
| 97685 | codeunit (test) | Mfg Planning Tests ori |
| 97686 | codeunit (test library) | Mfg Planning Test Lib ori |
| 97687 | codeunit (test) | Mfg Planning Perm Tests ori |
| 97688 | table (test MCP fixture) | Mfg Planning MCP Fixture ori |
| 97689 | codeunit (test MCP fixture) | Mfg Planning MCP Tests ori |
| 97691 | codeunit (raw test fixture) | Mfg Planning RawData ori |
| 97692 | table (raw fixture ownership) | Mfg Planning Owned ori |
| 97693 | codeunit (test library) | Mfg Test Register Cleanup ori |
| 97694 | codeunit (test library) | Mfg Register Test Lib ori |
| 10077107 | enumextension | Mfg Reverse MsgType ori |
| 10077108 | codeunit | Mfg Output Reverse ori |
| 10077109 | codeunit | Mfg Consumption Reverse ori |
| 10077110 | codeunit | Mfg Reverse Plan ori |
| 10077111 | codeunit | Mfg Reverse Proc ori |
| 10077112 | codeunit | Mfg Reverse Contract ori |
| 10077113 | codeunit | Prod Order Replan Impl ori (enum value 10077113) |
| 10077114 | codeunit | Prod Order Replan Proc ori |
| 10077115 | codeunit | Prod Order Reschedule Impl ori (enum value 10077115) |
| 10077116 | codeunit | Prod Order Reschedule Proc ori |
| 97653 | codeunit (test) | Mfg Reverse Tests ori |
| 97654 | codeunit (test) | Mfg Reverse Perm Tests ori |
| 97655 | table (test fixture) | Mfg Reverse MCP Fixture ori |
| 97656 | codeunit (test fixture) | Mfg Reverse Test Lib ori |
| 97657 | codeunit (test fault) | Mfg Reverse Fault ori |
| 10077105 | codeunit | Mfg Exchange Impl ori (enum value 10077105, confirmation) |
| 10077106 | codeunit | Mfg Exchange Contract ori |
| 10077101 | codeunit | Mfg Exchange Proc ori |
| 97646 | codeunit (test) | Mfg Exchange Tests ori |
| 10077102 | codeunit | Mfg WhereUsed Impl ori (enum value 10077102) |
| 10077103 | codeunit | Mfg WhereUsed Contract ori |
| 10077104 | codeunit | Mfg WhereUsed Calc ori |
| 97649 | codeunit (test) | Mfg WhereUsed Tests ori |
| 97650 | codeunit (test fixture) | Mfg WhereUsed Fixture ori |
| 97651 | table (test MCP fixture) | Mfg WhereUsed MCP Fixture ori |
| 10077035 | codeunit | Mfg Registration ori |
| 10077117 | codeunit | Mfg App Status ori (Help.Apps.Get status subscriber, #50) |
| 97684 | codeunit (test) | Mfg App Status Tests ori |
| 10077036 | permissionset | BIFROST Mfg ori |
| 10077037 | permissionsetextension | BIFROST MfgFull ori |
| 10077038 | permissionsetextension | BIFROST MfgRead ori |
| 10077039 | enumextension | Mfg ProdOrder MsgType ori |
| 10077040 | codeunit | Mfg ProdOrder Contract ori |
| 10077041 | codeunit | Prod Order Create Impl ori |
| 10077042 | codeunit | Prod Order Refresh Impl ori |
| 10077043 | codeunit | Prod Order Refresh Proc ori |
| 10077044 | codeunit | Mfg Prod Order Lookup ori |
| 10077045 | codeunit | Mfg Prod Order Request ori |
| 10077046 | table | Mfg Write Gate ori |
| 10077047 | codeunit | Mfg Write Check ori |
| 10077050 | table | Mfg Posting ori |
| 10077051 | permissionset | BIFROST MfgPost ori |
| 10077052 | enumextension | Mfg Status MsgType ori |
| 10077053 | codeunit | Mfg Posting Gate ori |
| 10077054 | codeunit | Mfg Status Contract ori |
| 10077055 | codeunit | Prod Order Status Impl ori |
| 10077056 | codeunit | Prod Order Status Proc ori |
| 10077057 | codeunit | Prod Order Finish Impl ori |
| 10077058 | codeunit | Prod Order Finish Proc ori |
| 10077059 | codeunit | Prod Ord Fin Check Impl ori |
| 10077060 | codeunit | Prod Order Finish Check ori |
| 10077061 | codeunit | Prod Order Confirm ori |
| 10077062 | codeunit | Prod Order Restrict ori |
| 10077063 | codeunit | Mfg Write Context ori |
| 10077070 | enumextension | Mfg ProdJnl MsgType ori |
| 10077071 | codeunit | Mfg ProdJnl Contract ori |
| 10077072 | codeunit (Manufacturing.ProductionJournal.Get) | Prod Jnl Get Impl ori |
| 10077073 | codeunit (Manufacturing.ProductionJournal.PreviewPost) | Prod Jnl Preview Impl ori |
| 10077074 | codeunit (Manufacturing.ProductionJournal.Post) | Prod Jnl Post Impl ori |
| 10077075 | codeunit (Codeunit.Run boundary) | Prod Jnl Post Proc ori |
| 10077076 | codeunit (builder) | Prod Jnl Builder ori |
| 10077078 | codeunit (context and date/basis subscriber) | Prod Jnl Events ori |
| 10077079 | codeunit (confirm counter) | Prod Jnl Confirm ori |
| 10077080 | codeunit (request reader) | Prod Jnl Request ori |
| 97640 | codeunit (test) | Prod Jnl Get Tests ori |
| 97642 | codeunit (test) | Prod Jnl Post Tests ori |
| 97645 | codeunit (test) | Prod Jnl Contract Tests ori |
| 97647 | codeunit (test library) | Prod Jnl Test Lib ori |
| 97620 | codeunit (test) | Prod Order Status Tests ori |
| 97621 | codeunit (test) | Prod Order Finish Tests ori |
| 97622 | codeunit (test) | Prod Ord Finish Post Tests ori |
| 97623 | codeunit (test) | Mfg Omit Commit Tests ori |
| 97624 | codeunit (test) | Mfg Posting Gate Tests ori |
| 97625 | codeunit (test) | Prod Order Restrict Tests ori |
| 97626 | codeunit (test) | Mfg Status Contract Tests ori |
| 97627 | permissionset (test, no token) | Mfg NoPost Tst ori |
| 97629 | codeunit (test library) | Mfg Status Test Lib ori |
| 10077085 | enumextension | Mfg BOMRtg MsgType ori |
| 10077086 | codeunit | Mfg BOMRtg Contract ori |
| 10077087 | codeunit | Prod BOM Status Impl ori |
| 10077088 | codeunit | Prod BOM Status Proc ori |
| 10077089 | codeunit | Routing Status Impl ori |
| 10077090 | codeunit | Routing Status Proc ori |
| 10077091 | codeunit | BOM Routing Restrict ori |
| 10077092 | codeunit | BOM Routing Events ori |
| 10077093 | codeunit | BOM Routing Context ori |
| 10077094 | codeunit | Prod BOM Copy Impl ori |
| 10077095 | codeunit | Prod BOM Copy Proc ori |
| 10077096 | codeunit | Routing Copy Impl ori |
| 10077097 | codeunit | Routing Copy Proc ori |
| 10077098 | codeunit | Mfg Copy Contract ori |
| 10077082 | codeunit | Prod Order Demand Impl ori (enum value 10077082, Manufacturing.ProductionOrder.CreateFromDemand) |
| 10077083 | codeunit | Prod Order Demand Proc ori |
| 10077084 | codeunit (plan reader and confirm counter) | Prod Order Demand Plan ori |
| 10077099 | codeunit | Mfg Demand Contract ori |
| 10077100 | codeunit (manual subscriber) | Prod Order Demand Events ori |
| 97600 | codeunit (test) | Mfg Test Install ori |
| 97601 | codeunit (test) | Mfg Test Upgrade ori |
| 97602 | codeunit (test) | Mfg Registration Tst ori |
| 97603 | permissionset (test) | Mfg Platform Tst ori |
| 97604 | codeunit (test) | Prod Order Create Tests ori |
| 97605 | codeunit (test) | Prod Order Refresh Tests ori |
| 97606 | codeunit (test) | Mfg ProdOrder Contract Tst ori |
| 97607 | codeunit (test) | Mfg Test Data ori |
| 97608 | codeunit (test) | Mfg ProdOrder Perm Tests ori |
| 97609 | permissionset (test) | Mfg NoGrant Tst ori |
| 97610 | codeunit (test) | Mfg ProdOrder Rollback Tst ori |
| 97611 | codeunit (test) | Mfg Licence Probe Tst ori |
| 97612 | table (test) | Mfg Licence Result Tst ori |
| 97613 | codeunit (test) | Mfg Licence Tests ori |
| 97614 | codeunit (test fixture) | Mfg MCP Fixture Tst ori |
| 97615 | codeunit (test) | Mfg Native Refresh Tst ori |
| 97616 | codeunit (test cleanup) | Mfg MCP Cleanup Tst ori |
| 97617 | codeunit (test) | Mfg MCP Cleanup Tests ori |
| 97680 | codeunit (test) | Prod Order Certify Loop ori |
| 97681 | codeunit (test) | Prod Order Replan Tests ori |
| 97682 | codeunit (test) | Prod Order Resched Tests ori |
| 97683 | codeunit (test library) | Mfg Schedule Test Lib ori |
| 97660 | codeunit (test) | Prod BOM Status Tests ori |
| 97661 | codeunit (test) | Routing Status Tests ori |
| 97662 | codeunit (test) | BOM Routing Restrict Tests ori |
| 97663 | codeunit (test) | BOM Routing Contract Tests ori |
| 97664 | codeunit (test) | BOM Routing Perm Tests ori |
| 97665 | codeunit (test) | BOM Rtg OmitCommit Tests ori |
| 97666 | codeunit (test) | BOM Routing Test Lib ori |
| 97667 | page (test only) | BOM Routing Fixtures ori |
| 97668 | permissionset (test) | BOM Rtg NoGrant ori |
| 97697 | codeunit (test) | BOM Rtg Setup Mode Tests ori |
| 97698 | codeunit (test library) | BOM Rtg Setup Mode Lib ori |
| 97671 | codeunit (test) | Prod BOM Copy Tests ori |
| 97672 | codeunit (test) | Routing Copy Tests ori |
| 97641 | codeunit (test) | Prod Order Demand Tests ori |
| 97643 | codeunit (test) | Mfg Demand Perm Tests ori |
| 97644 | codeunit (test library) | Mfg Demand Test Lib ori |
| 97646 | table (test MCP fixture) | Mfg Demand MCP Fixture ori |
| 97652 | codeunit (test) | Mfg Demand Fixture Tests ori |
| 97676-97679 | reserved | unused; the story name BOM Routing OmitCommit Tests ori is 32 characters, so 97665 uses the shortened name |

The version commit suppression uses a locally bound manual subscriber. Its lifetime is the status call, including exception unwinding; the single-instance context reports that binding without retaining a Boolean after an error.


| Id | Object | Name |
| --- | --- | --- |
| 10077048 | codeunit | Mfg Component Get Impl ori |
| 10077049 | codeunit | Mfg Statistics Get Impl ori |
| 10077064 | enumextension | Mfg Order Read MsgType ori |
| 10077065 | codeunit | Mfg Order Read Request ori |
| 10077066 | codeunit | Mfg Order Read Calc ori |
| 10077067 | codeunit | Mfg Order Read Contract ori |
| 97628 | codeunit (test) | Mfg Order Read Tests ori |
| 97630 | codeunit (test fixture) | Mfg Read Fixture ori |
| 97631 | codeunit (test) | Mfg Read Permissions ori |
| 97632 | permissionset (test) | Mfg Read NoGrant ori |
| 97633 | table (test fixture) | Mfg Read MCP Fixture ori |
| 97634 | codeunit (test) | Mfg Read Fixture Tests ori |
| 97618 | codeunit (test fixture) | Mfg MCP Amend Fixture Tst ori |
| 97619 | codeunit (test) | Mfg MCP Amend Fix Tests ori |
| 97648 | codeunit (test) | Prod Jnl Gap Tests ori |
| 97695 | permissionset (test) | Mfg OrdRead Tst ori |
| 97696 | permissionset (test) | Mfg JnlWrite Tst ori |
| 97669 | codeunit (test) | Prod Order Amend Tests ori |
| 10077068 | codeunit | Prod Order Reopen Impl ori (enum value 10077068) |
| 10077069 | codeunit | Prod Order Reopen Proc ori |
| 10077077 | codeunit (single-instance adapter scope) | Prod Order Reopen Scope ori |
| 10077081 | codeunit (local manual subscriber) | Prod Order Reopen Events ori |
| 97635 | codeunit (test) | Prod Order Reopen Tests ori |
| 97636 | codeunit (test) | Mfg Reopen Perm Tests ori |
| 97637 | codeunit (test fixture) | Mfg Reopen Fixture ori |
| 97638 | table (test MCP fixture) | Mfg Reopen MCP Fixture ori |
| 97639 | codeunit (test) | Mfg Reopen Fixture Tests ori |

## Documentation

All public documentation lives in the [businesscentralal/bifrost](https://github.com/businesscentralal/bifrost)
site repository and is published at <https://docs.bifrost.origo.is>.

| What | Where |
| --- | --- |
| Product documentation | <https://docs.bifrost.origo.is/en-us/manufacturing/> |
| Bifröst documentation home | <https://docs.bifrost.origo.is> |
| Release notes | [CHANGELOG.md](CHANGELOG.md) |

---

## Dependencies

| App | ID | Publisher | Version |
| --- | --- | --- | --- |
| Bifrost Foundation | `7505e808-6e52-4b96-a328-82573391297a` | Origo | 28.0.11.669 |
| Base Application | | Microsoft | 28.2.0.0 (application floor) |

---

## Repository layout

| Folder | Content |
| --- | --- |
| `app/` | The AppSource app (`Bifrost Manufacturing`), registration, permission sets, production planning, and production BOM and routing status message types |
| `test/` | Test app (`Bifrost Manufacturing - Tests`) |
| `tools/` | Pipeline guard scripts |
| `.AL-Go/`, `.github/`, `.alpaca/` | AL-Go for GitHub / COSMO Alpaca pipeline configuration |

Owned production-order MCP fixtures record their company name and SystemId in the global test receipt. After removing that owned company, run test codeunit 97616 to delete only its receipt; cleanup refuses while either the company identity or name exists. Codeunit 97617 covers removal, idempotence, foreign-receipt preservation and live/missing-company guards.

Manufacturing write messages require `BIFROST Mfg ori` or `BIFROST Full ori`.
The read role receives only read access to the empty permission gate; broad native
Execute grants do not confer Manufacturing write access. Native record permissions remain required.

`Manufacturing.ProductionOrder.CheckFinish` requires native read access to Production Order,
Prod. Order Line and Prod. Order Component. Missing any of these rights returns
`PermissionDenied` with a translated explanation and `nextStep`, before the order is read.
It does not require `BIFROST MfgPost ori`; Finish does. Finish permission tests send
`expectedCount: 1` because Foundation checks confirmation before the posting token.
Issue #82 regressions are in test codeunit 97676 (`Mfg Finish Denied Tests ori`), with
test permission sets 97678–97679 isolating missing line and component read access.

Permission regressions run through Foundation’s public dispatcher. Read-role dispatch tests
also assign `BIFROST API ori` for the persisted message envelope; that transport role
does not grant write access to the Manufacturing gate. Test-only helper Execute grants
keep the checks independent of test order. Full-role success and missing native table
permissions are checked separately in fresh sessions on Foundation main.

## Capacity load (#30)

`Manufacturing.CapacityLoad.Get` reads work or machine center load without changing business data. Send `type` (`workCenter` or `machineCenter`), `no` or `systemId`, inclusive `startingDate` and `endingDate` in YYYY-MM-DD format, and `periodType` (`day`, `week`, `month`). Send exactly one identifier. A conflicting pair returns ConflictingIdentifiers; a matching pair returns InvalidParameterFormat.

The response identifies the center and its `capacityUnitOfMeasure`. Each `periods[]` row contains inclusive dates, effective `capacity`, `allocatedQuantity`, `availability` (capacity minus allocation), and `loadPercent` (allocation / capacity × 100, rounded to two decimals). At zero capacity, `loadPercent` is JSON null. ISO weeks start Monday; first and last periods are clipped to the requested dates. Demand follows the same native FlowFields as Work Center Load and Machine Center Load, including all production-order statuses. The native pages display the percentage to one decimal.

The Bifrost Read role with Manufacturing access is sufficient. Unknown or conflicting identifiers, invalid dates or JSON values, undeclared keys and blocked centers produce structured, logged refusals with a localized next step. A center with no calculated calendar returns zero capacity. Help chapters remain English in both languages; discovery and refusal text are translated to Icelandic.

See [the capacity request and response examples](docs/capacity-load.md). Calendar calculation belongs to #70.

`Manufacturing.CapacityJournal.Post` posts confirmed capacity lines through native BC. Every line requires a released production order and an operation at the selected center. Unlinked lines are refused under ruling 7912908731 point 6 after two identical native stop-time posting refusals. The request is atomic and requires `expectedCount` equal to its line count plus the Manufacturing posting role. A retry of a posted request is refused with the matching capacity ledger entry number; `repeatAfterEntryNo` allows an intentional additional posting. See [capacity journal posting](docs/capacity-journal-post.md).

## Production planning carry out

`Manufacturing.PlanningWorksheet.CarryOut` carries out accepted production suggestions in a named planning worksheet. It supports New, Change Qty., Reschedule and Resched. & Chg. Qty. for Planned and Firm Planned orders. Omit `lineNos` to select accepted production lines; an explicit nonempty array removes duplicates and reports ineligible lines in `skipped`.

Omit `expectedCount` to receive the number of unique eligible lines without changing data, then repeat with that count. New orders default to FirmPlanned; `prodOrderStatus: Planned` affects only new orders. Cancel stays skipped, Released targets refuse the entire request before confirmation, and a later failure rolls back every earlier order change and worksheet removal. Purchase, transfer and assembly suggestions use `Inventory.PlanningWorksheet.CarryOut`. Requires the Manufacturing write role plus native permissions.
