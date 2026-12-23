import Foundation

nonisolated protocol ApplicationPreparing: Sendable {
  func prepare() async throws
}

nonisolated protocol PlanningRepository: Sendable {
  func plan(for week: WeekID) async throws -> WeeklyPlanSnapshot?
  func resolvePlan(for week: WeekID) async throws -> WeeklyPlanSnapshot
  func ensurePlan(for week: WeekID) async throws -> WeeklyPlanSnapshot
  func addGoal(to week: WeekID, configuration: GoalConfiguration) async throws
    -> PlannedGoalSnapshot
  func updateGoal(id: UUID, configuration: GoalConfiguration) async throws -> PlannedGoalSnapshot
  func removeGoal(id: UUID, effectiveOn day: LocalDay) async throws -> PlannedGoalSnapshot
  func reorderGoals(in week: WeekID, orderedIDs: [UUID]) async throws -> WeeklyPlanSnapshot
  func carryForward(from source: WeekID, to target: WeekID) async throws -> WeeklyPlanSnapshot
}

nonisolated protocol DailyTrackingRepository: Sendable {
  func myDaySnapshot(for day: LocalDay) async throws -> MyDaySnapshot
  func daySnapshot(for day: LocalDay) async throws -> DayActivitySnapshot
  func recordCheckoff(goalID: UUID, on day: LocalDay) async throws -> GoalCheckoffSnapshot
  func removeCheckoff(goalID: UUID, on day: LocalDay) async throws -> GoalCheckoffSnapshot?
  func recordIndulgence(categoryID: UUID) async throws -> IndulgenceOccurrenceSnapshot
  func removeLatestIndulgence(categoryID: UUID, on day: LocalDay) async throws
    -> IndulgenceOccurrenceSnapshot?
}

nonisolated protocol IndulgenceCategoryRepository: Sendable {
  func customIndulgenceTypes() async throws -> [IndulgenceCategorySnapshot]
  func createIndulgenceType(name: String) async throws -> IndulgenceCategorySnapshot
  func renameIndulgenceType(id: UUID, name: String) async throws -> IndulgenceCategorySnapshot
  func archiveIndulgenceType(id: UUID) async throws
}

nonisolated protocol HistoryRepository: Sendable {
  func weekSnapshot(for week: WeekID) async throws -> WeekActivitySnapshot
  func monthSnapshot(for month: MonthID) async throws -> MonthActivitySnapshot
  func dayHistory(for day: LocalDay) async throws -> DayActivitySnapshot
  func recordHistoricalCheckoff(goalID: UUID, on day: LocalDay) async throws
    -> DayActivitySnapshot
  func removeHistoricalCheckoff(goalID: UUID, on day: LocalDay) async throws
    -> DayActivitySnapshot
  func removeHistoricalOccurrence(id: UUID, on day: LocalDay) async throws
    -> HistoricalOccurrenceDeletion
  func restoreHistoricalOccurrence(_ token: HistoricalOccurrenceUndoToken) async throws
    -> DayActivitySnapshot
  func abandonHistoricalOccurrenceRestore(_ token: HistoricalOccurrenceUndoToken) async
}
