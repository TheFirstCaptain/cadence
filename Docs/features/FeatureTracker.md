# Feature Tracker

## Phases

`Proposed`, `Clarifying`, `Planned`, `Approved`, `Building`, `Validating`, `Reviewing`, `Done`, `Blocked`, and `Deferred`.

Use one outcome-oriented record per coherent capability. Keep implementation details in the feature document. Update `Docs/AcceptanceTests.md` when behavior changes and create a decision record before crossing a product or architecture boundary.

| ID | Title | Status | Phase | Feature document | Last updated | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| F-001 | Agentic Coding Harness | Complete | Done | [F-001.md](./F-001.md) | 2026-10-30 | Added documentation-impact assessment, same-change reconciliation checkpoints, template prompts, and deterministic policy guards. |
| F-001A | Repository README | Complete | Done | [F-001A.md](./F-001A.md) | 2026-10-24 | Added a public project overview, current status, documentation map, and contributor orientation. |
| F-002 | iOS Project Foundation | Complete | Done | [F-002.md](./F-002.md) | 2026-10-30 | All five slices, accessibility matrix, independent integration review, and local/hosted full gates are complete; run `41135991220` passed revision `6c580e57`. |
| F-002A | Domain and Calendar Foundation | Complete | Done | [F-002A.md](./F-002A.md) | 2026-10-27 | Added validated civil dates and weeks, Goal frequencies, injected system values, and DST, travel, rollover, and decoding tests. |
| F-002B | SwiftData Schema V1 | Complete | Done | [F-002B.md](./F-002B.md) | 2026-10-28 | Added Schema V1, local-only container factories, migration declaration, fixed built-ins, rollback-safe seeding, and persistence tests. |
| F-002C | Repository and Persistence Boundary | Complete | Done | [F-002C.md](./F-002C.md) | 2026-10-28 | Added the ModelActor store, focused repositories, immutable snapshots, transaction invariants, rollback, concurrency, and reopen tests. |
| F-002D | Three-Tab Application Shell | Complete | Done | [F-002D.md](./F-002D.md) | 2026-10-28 | Added the My Day default tab, My Goals and History placeholders, exact three-tab coverage, and navigation smoke tests. |
| F-002E | Quality and CI Contract | Complete | Done | [F-002E.md](./F-002E.md) | 2026-10-30 | Hosted run `41036710609` passed all 37 tests on revision `1d53b606`; local/CI parity and readiness guards are validated. |
| F-003 | My Day | Complete | Done | [F-003.md](./F-003.md) | 2026-11-01 | All three slices passed independent review, local and hosted full gates, documentation reconciliation, and manual validation; run `41309021579` attempt 2 validated `6be6c77`. |
| F-003A | My Day Presentation Foundation | Complete | Done | [F-003A.md](./F-003A.md) | 2026-10-31 | Repository-backed states, grouping, progress, routing, and lifecycle refresh passed 47 local/hosted tests plus the manual accessibility matrix; run `41194848106` validated `3f72a5e4`. |
| F-003B | My Day Goal Checkoffs | Complete | Done | [F-003B.md](./F-003B.md) | 2026-11-01 | One-tap complete/undo, rollback, relaunch, concurrency guards, 56-test full gate, independent review, and manual accessibility validation passed. |
| F-003C | iIndulged Quick Logging | Complete | Done | [F-003C.md](./F-003C.md) | 2026-11-01 | Atomic counters, production symbol reconciliation, rollback, local-day concurrency guards, full-gate evidence, and manual validation passed. |
| F-004 | My Goals | Complete | Done | [F-004.md](./F-004.md) | 2026-11-07 | All slices, integrated manual validation, independent review, and local/hosted 102-test gates passed; run `42371290847` validates `7d963e26`. |
| F-004A | Weekly Plan Lifecycle | Complete | Done | [F-004A.md](./F-004A.md) | 2026-11-01 | Atomic multi-week carry-forward, My Goals states, My Day integration, 83-test full gate, hosted evidence, independent review, and manual validation passed. |
| F-004B | Goal Editor | Complete | Done | [F-004B.md](./F-004B.md) | 2026-11-03 | Focused add/edit, frequency and name validation, active-week refresh, independent review, 90-test full gate, documentation reconciliation, and manual validation passed. |
| F-004C | Goal Organization and Removal | Complete | Done | [F-004C.md](./F-004C.md) | 2026-11-07 | Implementation, independent review, local/hosted 102-test gates, documentation reconciliation, and manual validation passed; run `42371290847` validates `7d963e26`. |
| F-005 | History | Complete | Done | [F-005.md](./F-005.md) | 2026-11-22 | All four slices passed independent review, local/hosted validation, documentation reconciliation, and their required hands-on accessibility matrices. |
| F-005A | Week History Foundation | Complete | Done | [F-005A.md](./F-005A.md) | 2026-11-10 | Week aggregation, navigation, lifecycle refresh, independent reviews, local/hosted 115-test gates, and the manual accessibility matrix passed; run `42688043710` validates `e36d2c54`. |
| F-005B | Month History | Complete | Done | [F-005B.md](./F-005B.md) | 2026-11-14 | Month aggregation, boundary fixtures, accessibility correction, independent review, hands-on matrix, and local/hosted 126-test gates passed; run `43470160752` attempt 2 validates `fd9237c`. |
| F-005C | Day History Detail | Complete | Done | [F-005C.md](./F-005C.md) | 2026-11-22 | Independent reviews, local validation, hands-on accessibility, and immutable hosted run `45030208178` passed. |
| F-005D | Historical Corrections | Complete | Done | [F-005D.md](./F-005D.md) | 2026-11-22 | Guarded corrections, exact Undo, independent reviews, local/hosted 143-test gates, and hands-on accessibility passed. |
| F-006 | Custom iIndulged Types | Active | Validating | [F-006.md](./F-006.md) | 2026-12-23 | The 149-test local full gate passed with the editor focus and name checks. Hosted and remaining hands-on accessibility checks are pending. |
