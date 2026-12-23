# Cadence Architecture

## Current state

Cadence's project foundation, My Day, My Goals, and repository-backed Week, Month, Day detail, and historical corrections are complete. F-002A provides validated Gregorian civil dates, Monday-through-Sunday week identity, Goal frequencies, and injectable system values. F-002B provides the versioned local-only SwiftData schema, migration declaration, container factories, and fixed built-in iIndulged category seeding. F-002C provides the actor-backed repository and transaction boundary. F-002D provides the accessible three-tab shell with My Day selected by default. F-002E provides the local and hosted quality gates, semantic drift guards, negative fixtures, focused fast scheme, and deterministic simulator readiness. F-003 provides repository-backed My Day presentation, serialized optimistic Goal checkoffs, and atomic iIndulged quick logging with rollback, local-day guards, and accessible feedback. F-004 provides atomic weekly-plan lifecycle and carry-forward, focused Goal creation and editing, persisted ordering, manageable-list guidance, and history-preserving removal. F-005A provides atomic Week aggregation, prior/Today navigation, lifecycle refresh, effective active-date targets, neutral category distribution, and accessible row summaries. F-005B provides atomic calendar-Month aggregation, complete overlapping weeks, preserved-local-day occurrence totals, accessible outside-month treatment, and Week drill-down. F-005C provides push navigation to a destination-owned immutable Day read, historically ordered Goal/checkoff and occurrence rows, saved-zone time formatting with deterministic UTC-offset fallback, and recoverable Day-scoped loading. B-003 gives every UI test explicit application lifecycle ownership and permanently rejects unmanaged launches across the UI-test target.

## Intended platform

- Native iPhone application targeting iOS 27 or later.
- Portrait-only interface in V1; iPad and landscape layouts are out of scope.
- SwiftUI presentation.
- Local-only SwiftData persistence behind a repository/service boundary.
- A versioned, CloudKit-compatible schema from the first release, with iCloud sync disabled until a separate feature is approved and validated.
- No account, server, analytics, or cloud dependency in the initial version.

## Responsibilities

- `App/`: composition root, navigation, dependency setup, scene lifecycle.
- `Models/`: immutable weekly plan boundaries, Goals and their frequencies, checkoffs, iIndulged categories, and indulgence occurrences.
- `Views/`: the three primary tabs My Day, My Goals, and History; focused sheets and drill-down details.
- `Components/`: reusable controls and visual building blocks without feature ownership.
- `Services/`: persistence adapters, calendar/week calculations, notifications, and future integrations.

## Project identity and testing

- Product and display name: Cadence.
- Bundle identifier: `com.kirkgartside.cadence`.
- Signing: automatic, using the user's selected Apple development team.
- Swift Testing: domain models, repositories, calendar logic, aggregation, migrations, and failure paths.
- XCTest UI in F-002: launch, default-tab, and three-tab navigation smoke coverage. Complete workflows belong to F-003 through F-005.
- Date-sensitive behavior receives injected clock, Gregorian calendar, and time-zone dependencies.
- Local and CI validation call the same repository-owned quality command.
- Simulator validation disables code signing and never requires a personal development team or signing secret.

## Domain and persistence design

- Product dates use Gregorian civil dates in the recording time zone with fixed Monday-through-Sunday weeks; locale affects presentation, not week boundaries.
- `LocalDay` and `WeekID` are immutable Sendable domain values. Persisted activity keeps its precise instant, Gregorian date components, canonical day key, time-zone identifier, and UTC offset captured at creation.
- Each Monday-through-Sunday plan owns week-specific Goal snapshots. Carry-forward creates a new planned record with a stable lineage identifier rather than mutating one Goal across weeks.
- Renames and frequency changes relabel and recalculate the entire active week, including earlier active-week days; prior weeks remain unchanged.
- Removing a Goal ends its active interval instead of physically deleting the data required by History.
- The five built-in iIndulged categories use fixed app-defined UUIDs and idempotent seeding. Future removal archives a category rather than orphaning History.
- Persistence is serialized through one actor-backed SwiftData store. SwiftData models and `ModelContext` never cross that isolation boundary.
- Repositories return immutable Sendable domain snapshots and are separated by responsibility: planning, daily tracking, and History.

## Schema Version 1

- `WeeklyPlanRecord`: week identity, Gregorian/calendar context, planning time zone, timestamps, and optional planned-Goal relationships.
- `PlannedGoalRecord`: week-specific identity, stable lineage ID, name and normalized name, frequency, optional Custom target, sort order, active interval, timestamps, optional plan/checkoff relationships.
- `GoalCheckoffRecord`: ID, durable planned-Goal ID, precise instant, preserved local-date/time-zone fields, timestamps, and optional Goal relationship.
- `IndulgenceCategoryRecord`: fixed or generated ID, name and normalized name, SF Symbol name, sort order, built-in/active flags, timestamps, and optional occurrence relationships.
- `IndulgenceOccurrenceRecord`: ID, durable category ID, precise instant, preserved local-date/time-zone fields, timestamp, and optional category relationship.

Repository transactions enforce one canonical plan per week, normalized Goal-name uniqueness within a plan, valid frequency/target combinations, one checkoff per Goal/local day, active-interval guards, ordered carry-forward, and latest-occurrence removal.

## App composition and concurrency

- Custom iIndulged types use one local repository backed by the existing store actor and Schema V1 category records. Category edits atomically enforce unique names and protect built-ins. A successful edit refreshes My Day and invalidates retained History. Archived types accept no new occurrences, but My Day includes them while today still has occurrences that can be corrected.

- One Xcode project with `Cadence`, `CadenceTests`, and `CadenceUITests` targets and a shared scheme.
- No workspace, internal framework, package split, or third-party dependency initially.
- `CadenceApp` owns an asynchronous bootstrap that creates the local ModelContainer, one actor-backed store, live system-value providers, and the `AppDependencies` composition root. Feature content appears only after idempotent store preparation succeeds.
- Startup failure preserves the local store and presents a calm retry surface. Cadence never silently substitutes in-memory storage, deletes the store, or exposes raw persistence errors.
- Feature view models are `@MainActor`; views use constructor or environment injection and never import SwiftData for mutation. My Goals serializes add, edit, reorder, and removal mutations through one refresh-generation contract, validates the displayed local-week identity before writing, and reconciles successful mutations from immutable snapshots returned by the planning repository. Reorder rolls back its optimistic presentation on failure; removal uses the freshly validated local day and preserves earlier History. Successful planning mutations advance a narrow composition-owned revision so My Day refreshes without coupling feature models or exposing persistence details.
- My Day reads one atomic immutable snapshot through `DailyTrackingRepository`, including Goals, checkoffs, relevant iIndulged categories, and current-day occurrences. Its MainActor presentation model derives Goal groups, capped progress, and ordered daily counters. Goal and iIndulged mutations share serialized optimistic state, validate the displayed local day, and roll back only when the repository mutation fails. Foreground, significant-time, time-zone, and rescheduled local-midnight events recapture the current instant and time zone; coalesced refresh and generation checks prevent older reads or mutations from replacing newer state.
- History reads one atomic immutable Week snapshot through `HistoryRepository`, including the plan, checkoffs, relevant categories, and occurrences keyed by their preserved local dates. Its MainActor model owns current/prior Week navigation, follows the current week only while the user is already there, retains its selected period on tab re-entry, refreshes for lifecycle and repository changes, and uses generation checks so older reads cannot replace newer navigation. Week presentation derives effective Goal targets from inclusive active dates, keeps active zero-count categories visible, and includes archived categories only when that Week contains an occurrence.
- Month History reads one atomic immutable snapshot containing every complete Monday-through-Sunday week overlapping a Gregorian calendar month plus month-scoped iIndulged occurrences. A validated Month identity owns 4–6-row geometry and majority-of-week mapping. One explicit period model and generation guard span Week/Month switching, navigation, lifecycle refresh, and Week drill-down.
- Day History pushes from an enabled Week date into a destination-owned model that reads one immutable Day snapshot. The store rejects duplicate category identities and occurrences whose category cannot be resolved; presentation validates the requested Day identity and uses a generation guard so stale or failed reads remain scoped to the destination. Goal rows are noninteractive and deterministic; occurrences retain instant ordering and display the stored time-zone abbreviation or an explicit fixed UTC offset when the saved identifier is unavailable.
- Swift 6 language mode and complete concurrency checking are enabled. `@unchecked Sendable` is not used to hide isolation problems.

## Boundaries

- Views render state and send user intent; they should not own persistence rules.
- Calendar calculations belong in a testable service and must use explicit Gregorian calendars and time zones; locale is used only for presentation.
- Weekly plans run Monday through Sunday. Sunday Planning edits the upcoming week without mutating the Sunday that ends the active week.
- Carried-forward Goals seed the upcoming plan. Midweek edits affect the active plan immediately while historical checkoffs remain attached to their original dates.
- Daily checkoffs and indulgence occurrences preserve their original local date and time-zone context so travel never regroups past History. New records use the device's current local calendar.
- Historical correction uses dedicated History-owned actor transactions that recapture current-day identity, reject current/future or mismatched Day intents, and return an authoritative immutable Day snapshot. An added past checkoff uses local noon on the selected civil date in that weekly plan's recorded time zone, falling back only to its validated recorded fixed offset, with matching stored local-day and offset context. Historical occurrence deletion preflights and registers an opaque, transient, one-use exact-restoration capability inside the store actor; one absolute 10-second Undo is destination-owned and abandons that capability on expiry or navigation. Successful mutations advance composition-owned History invalidation so retained Week and Month presentation refreshes even if subsequent Day presentation reconciliation fails.
- History derives weekly and calendar-month summaries from persisted records. Weekly Goal targets retain Monday-through-Sunday boundaries even when a week crosses a month boundary.
- Persistence must be accessed through a narrow boundary so migrations and test stores can be validated.
- Production uses an on-device SwiftData configuration with CloudKit explicitly disabled; tests use an in-memory configuration.
- Persisted records use app-generated UUID identity. Duplicate business rules are enforced in repository logic rather than SwiftData unique constraints.
- Relationships remain CloudKit-compatible: optional with explicit inverses where inference is unreliable, and without deny deletion rules.
- Schema evolution uses versioned SwiftData schemas and migration plans; new fields require safe defaults or optionality.
- Failed repository mutations must not expose partially updated UI state.
- Notifications, if approved, remain optional and must degrade safely when permission is denied.
- Domain models must not encode moral scores, punitive streaks, or health claims.
- V1 has no Settings tab; future preferences must justify a separate surface rather than displacing a primary workflow.

## High-risk areas

- Schema changes and migrations.
- Week boundaries, daylight-saving transitions, locale, and time-zone changes.
- Editing or deleting historical records.
- Notification scheduling and permission state.
- Export, sync, analytics, or any movement of private wellness data.
- Accessibility regressions that block Dynamic Type, VoiceOver, contrast, or reduced motion.

## Architecture decisions still required

None before project creation. Future CloudKit enablement, notifications, analytics, exports, and post-V1 schema changes each require their own reviewed decision.
