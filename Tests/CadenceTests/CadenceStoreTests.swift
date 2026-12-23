import Foundation
import SwiftData
import Synchronization
import Testing

@testable import Cadence

@MainActor
struct CadenceStoreTests {
  private let now = ISO8601DateFormatter().date(from: "2026-10-28T16:00:00Z")!
  private let newYork = TimeZone(identifier: "America/New_York")!
  private let week = WeekID(monday: LocalDay(year: 2026, month: 10, day: 26)!)!

  @Test
  func repositoryBoundaryUsesSendableValueTypes() {
    requireSendable(GoalConfiguration.self)
    requireSendable(WeeklyPlanSnapshot.self)
    requireSendable(PlannedGoalSnapshot.self)
    requireSendable(GoalCheckoffSnapshot.self)
    requireSendable(IndulgenceCategorySnapshot.self)
    requireSendable(IndulgenceOccurrenceSnapshot.self)
    requireSendable(HistoricalOccurrenceUndoToken.self)
    requireSendable(HistoricalOccurrenceDeletion.self)
    requireSendable(DayActivitySnapshot.self)
    requireSendable(MyDaySnapshot.self)
    requireSendable(WeekActivitySnapshot.self)
    requireSendable(MonthActivitySnapshot.self)
    requireSendable(RepositoryError.self)
  }

  @Test
  func customTypeRenameAndArchivePreserveHistoryAndTodayCorrection() async throws {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "cadence-custom-types-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Cadence.store")
    let builtInID = BuiltInIndulgenceCategories.all[2].id
    let builtInEntry: IndulgenceOccurrenceSnapshot
    do {
      let container = try CadenceModelContainerFactory.makeProductionContainer(url: url)
      let store = CadenceStore(modelContainer: container, dependencies: dependencies())
      try await store.prepare()
      builtInEntry = try await store.recordIndulgence(categoryID: builtInID)
    }
    let today = LocalDay(year: 2026, month: 10, day: 28)!
    let type: IndulgenceCategorySnapshot
    let entry: IndulgenceOccurrenceSnapshot
    do {
      let container = try CadenceModelContainerFactory.makeProductionContainer(url: url)
      let store = CadenceStore(modelContainer: container, dependencies: dependencies())
      try await store.prepare()
      type = try await store.createIndulgenceType(name: "  Late snacks  ")
      #expect(type.name == "Late snacks")
      #expect(type.sortOrder == 5)
      entry = try await store.recordIndulgence(categoryID: type.id)
      let renamed = try await store.renameIndulgenceType(id: type.id, name: "Evening snacks")
      #expect(renamed.id == type.id)
      try await store.archiveIndulgenceType(id: type.id)
    }

    let tomorrow = try #require(today.addingDays(1))
    let clock = Mutex(now)
    let container = try CadenceModelContainerFactory.makeProductionContainer(url: url)
    let reopened = CadenceStore(
      modelContainer: container,
      dependencies: CadenceStoreDependencies(
        date: DateProvider { clock.withLock { $0 } },
        timeZone: CurrentTimeZoneProvider { self.newYork },
        uuid: .live))
    try await reopened.prepare()
    #expect(try await reopened.customIndulgenceTypes().isEmpty)
    let day = try await reopened.dayHistory(for: today)
    let weekHistory = try await reopened.weekSnapshot(for: week)
    let month = try #require(MonthID(year: 2026, month: 10))
    let monthHistory = try await reopened.monthSnapshot(for: month)
    for categories in [day.categories, weekHistory.categories, monthHistory.categories] {
      let archived = try #require(categories.first { $0.id == type.id })
      #expect(archived.name == "Evening snacks")
      #expect(!archived.isActive)
    }
    for occurrences in [day.occurrences, weekHistory.occurrences, monthHistory.occurrences] {
      #expect(Set(occurrences) == [entry, builtInEntry])
    }

    let myDay = try await reopened.myDaySnapshot(for: today)
    #expect(myDay.categories.contains { $0.id == type.id && !$0.isActive })
    await expectError(.categoryNotFound) {
      try await reopened.recordIndulgence(categoryID: type.id)
    }
    await expectError(.duplicateCategoryName) {
      try await reopened.createIndulgenceType(name: " evening SNACKS ")
    }
    let nextMorning = now.addingTimeInterval(24 * 60 * 60)
    clock.withLock { $0 = nextMorning }
    let nextDay = try await reopened.myDaySnapshot(for: tomorrow)
    #expect(!nextDay.categories.contains { $0.id == type.id })
    let deletion = try await reopened.removeHistoricalOccurrence(id: entry.id, on: today)
    let restored = try await reopened.restoreHistoricalOccurrence(deletion.undoToken)
    #expect(restored.occurrences.contains(entry))
    clock.withLock { $0 = nextMorning.addingTimeInterval(-24 * 60 * 60) }
    #expect(try await reopened.removeLatestIndulgence(categoryID: type.id, on: today) == entry)
    let corrected = try await reopened.myDaySnapshot(for: today)
    #expect(!corrected.categories.contains { $0.id == type.id })
  }

  @Test
  func concurrentCustomTypeCreationReservesTheNameOnce() async throws {
    let store = try makeStore()
    try await store.prepare()

    async let first = try? store.createIndulgenceType(name: "Coffee")
    async let second = try? store.createIndulgenceType(name: " COFFEE ")
    let results = await [first, second].compactMap { $0 }
    #expect(results.count == 1)
    #expect(try await store.customIndulgenceTypes() == results)
  }

  @Test
  func customTypeValidationAndFailedWritesLeaveCategoriesIntact() async throws {
    let fails = Mutex(false)
    let store = try makeStore(beforeSave: {
      if fails.withLock({ $0 }) { throw InjectedFailure() }
    })
    try await store.prepare()
    let builtIn = BuiltInIndulgenceCategories.all[0]
    await expectError(.blankCategoryName) {
      try await store.createIndulgenceType(name: "  ")
    }
    await expectError(.categoryNameTooLong) {
      try await store.createIndulgenceType(name: String(repeating: "x", count: 61))
    }
    await expectError(.duplicateCategoryName) {
      try await store.createIndulgenceType(name: " junk FOOD ")
    }
    await expectError(.immutableCategory) {
      try await store.renameIndulgenceType(id: builtIn.id, name: "Changed")
    }
    await expectError(.immutableCategory) {
      try await store.archiveIndulgenceType(id: builtIn.id)
    }
    let visibleName = "Snacks 👩‍🍳"
    let type = try await store.createIndulgenceType(name: visibleName)
    #expect(type.name == visibleName)
    for invisibleName in [" \u{200D}\u{2060} ", "\u{2800}"] {
      await expectError(.blankCategoryName) {
        try await store.createIndulgenceType(name: invisibleName)
      }
      await expectError(.blankCategoryName) {
        try await store.renameIndulgenceType(id: type.id, name: invisibleName)
      }
    }
    fails.withLock { $0 = true }
    await expectError(.persistenceFailure) {
      try await store.createIndulgenceType(name: "Uncommitted")
    }
    await expectError(.persistenceFailure) {
      try await store.renameIndulgenceType(id: type.id, name: "Uncommitted")
    }
    await expectError(.persistenceFailure) {
      try await store.archiveIndulgenceType(id: type.id)
    }
    #expect(try await store.customIndulgenceTypes() == [type])
  }

  @Test
  func historicalCorrectionsUsePlanNoonAndRestoreExactOccurrence() async throws {
    let clock = Mutex(now)
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(
      modelContainer: container,
      dependencies: CadenceStoreDependencies(
        date: DateProvider { clock.withLock { $0 } },
        timeZone: CurrentTimeZoneProvider { self.newYork },
        uuid: .live))
    try await store.prepare()
    _ = try await store.ensurePlan(for: week)
    let goal = try await store.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let day = LocalDay(year: 2026, month: 10, day: 28)!
    let occurrence = try await store.recordIndulgence(
      categoryID: BuiltInIndulgenceCategories.all[2].id)

    clock.withLock { $0 = ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")! }
    let added = try await store.recordHistoricalCheckoff(goalID: goal.id, on: day)
    let checkoff = try #require(added.checkoffs.first)
    let components = Calendar(identifier: .gregorian).dateComponents(
      in: newYork, from: checkoff.instant)
    #expect(components.hour == 12)
    #expect(checkoff.localDay == day)
    #expect(checkoff.timeZoneIdentifier == newYork.identifier)
    #expect(checkoff.utcOffsetSeconds == -14_400)

    let removedCheckoff = try await store.removeHistoricalCheckoff(goalID: goal.id, on: day)
    #expect(removedCheckoff.checkoffs.isEmpty)

    let deletion = try await store.removeHistoricalOccurrence(id: occurrence.id, on: day)
    #expect(deletion.snapshot.occurrences.isEmpty)
    #expect(deletion.undoToken.day == day)
    let restored = try await store.restoreHistoricalOccurrence(deletion.undoToken)
    #expect(restored.occurrences == [occurrence])
    await expectError(.corruptedData) {
      try await store.restoreHistoricalOccurrence(deletion.undoToken)
    }
    await expectError(.corruptedData) {
      try await store.restoreHistoricalOccurrence(
        HistoricalOccurrenceUndoToken(id: UUID(), day: day))
    }
  }

  @Test
  func historicalCorrectionsRejectCurrentFutureAndWrongDay() async throws {
    let store = try makeStore()
    try await store.prepare()
    _ = try await store.ensurePlan(for: week)
    let goal = try await store.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let today = LocalDay(year: 2026, month: 10, day: 28)!
    let occurrence = try await store.recordIndulgence(
      categoryID: BuiltInIndulgenceCategories.all[2].id)

    await expectError(.staleDay) {
      try await store.recordHistoricalCheckoff(goalID: goal.id, on: today)
    }
    await expectError(.staleDay) {
      try await store.removeHistoricalOccurrence(id: occurrence.id, on: today.addingDays(-1)!)
    }
    #expect(try await store.dayHistory(for: today).occurrences == [occurrence])
  }

  @Test
  func historicalOccurrenceDeleteAndRestoreRollBackOnSaveFailure() async throws {
    let clock = Mutex(now)
    let shouldFail = Mutex(false)
    let zone = newYork
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(
      modelContainer: container,
      dependencies: CadenceStoreDependencies(
        date: DateProvider { clock.withLock { $0 } },
        timeZone: CurrentTimeZoneProvider { zone },
        uuid: .live,
        beforeSave: {
          if shouldFail.withLock({ $0 }) { throw InjectedFailure() }
        }))
    try await store.prepare()
    _ = try await store.ensurePlan(for: week)
    let goal = try await store.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let occurrence = try await store.recordIndulgence(
      categoryID: BuiltInIndulgenceCategories.all[2].id)
    clock.withLock { $0 = ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")! }

    shouldFail.withLock { $0 = true }
    await expectError(.persistenceFailure) {
      try await store.recordHistoricalCheckoff(goalID: goal.id, on: occurrence.localDay)
    }
    #expect(try await store.dayHistory(for: occurrence.localDay).checkoffs.isEmpty)
    shouldFail.withLock { $0 = false }
    _ = try await store.recordHistoricalCheckoff(goalID: goal.id, on: occurrence.localDay)
    shouldFail.withLock { $0 = true }
    await expectError(.persistenceFailure) {
      try await store.removeHistoricalCheckoff(goalID: goal.id, on: occurrence.localDay)
    }
    #expect(try await store.dayHistory(for: occurrence.localDay).checkoffs.count == 1)

    await expectError(.persistenceFailure) {
      try await store.removeHistoricalOccurrence(id: occurrence.id, on: occurrence.localDay)
    }
    #expect(try await store.dayHistory(for: occurrence.localDay).occurrences == [occurrence])

    shouldFail.withLock { $0 = false }
    let deletion = try await store.removeHistoricalOccurrence(
      id: occurrence.id, on: occurrence.localDay)
    shouldFail.withLock { $0 = true }
    await expectError(.persistenceFailure) {
      try await store.restoreHistoricalOccurrence(deletion.undoToken)
    }
    #expect(try await store.dayHistory(for: occurrence.localDay).occurrences.isEmpty)
  }

  @Test
  func historicalOccurrenceTokenCollisionCannotCommitDeletion() async throws {
    let clock = Mutex(now)
    let forcedID = Mutex<UUID?>(nil)
    let zone = newYork
    let store = CadenceStore(
      modelContainer: try CadenceModelContainerFactory.makeInMemoryContainer(),
      dependencies: CadenceStoreDependencies(
        date: DateProvider { clock.withLock { $0 } },
        timeZone: CurrentTimeZoneProvider { zone },
        uuid: UUIDProvider { forcedID.withLock { $0 } ?? UUID() }))
    try await store.prepare()
    let occurrence = try await store.recordIndulgence(
      categoryID: BuiltInIndulgenceCategories.all[2].id)
    clock.withLock { $0 = ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")! }
    forcedID.withLock { $0 = occurrence.id }

    await expectError(.identifierCollision) {
      try await store.removeHistoricalOccurrence(id: occurrence.id, on: occurrence.localDay)
    }
    #expect(try await store.dayHistory(for: occurrence.localDay).occurrences == [occurrence])
  }

  @Test
  func monthHistoryReadReturnsCompleteWeeksAndMonthScopedOccurrences() async throws {
    let store = try makeStore()
    try await store.prepare()
    _ = try await store.ensurePlan(for: week)
    let goal = try await store.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    _ = try await store.recordCheckoff(
      goalID: goal.id, on: LocalDay(year: 2026, month: 10, day: 28)!)
    let candyID = BuiltInIndulgenceCategories.all[2].id
    _ = try await store.recordIndulgence(categoryID: candyID)

    let month = MonthID(year: 2026, month: 10)!
    let snapshot = try await store.monthSnapshot(for: month)

    #expect(snapshot.month == month)
    #expect(snapshot.weeks.map(\.week) == month.overlappingWeeks)
    #expect(snapshot.weeks.count == 5)
    #expect(snapshot.weeks.flatMap { $0.activity.checkoffs }.map(\.plannedGoalID) == [goal.id])
    #expect(snapshot.occurrences.allSatisfy { month.contains($0.localDay) })
    #expect(snapshot.occurrences.map(\.categoryID) == [candyID])
    #expect(snapshot.categories.count == BuiltInIndulgenceCategories.all.count)
  }

  @Test
  func monthHistoryUsesPreservedLocalDayAndArchivedCategoryOnlyInsideBoundary() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(modelContainer: container, dependencies: dependencies())
    try await store.prepare()

    let context = ModelContext(container)
    let category = IndulgenceCategoryRecord(
      id: UUID(), name: "Tea", normalizedName: "tea", symbolName: "cup.and.saucer",
      sortOrder: 20, isBuiltIn: false, isActive: false,
      createdAt: now, updatedAt: now)
    let insideID = UUID()
    let outsideID = UUID()
    context.insert(category)
    context.insert(
      IndulgenceOccurrenceRecord(
        id: insideID, categoryID: category.id,
        instant: ISO8601DateFormatter().date(from: "2026-11-01T01:00:00Z")!,
        localDay: LocalDay(year: 2026, month: 10, day: 31)!,
        timeZoneIdentifier: "America/New_York", utcOffsetSeconds: -14_400,
        createdAt: now, updatedAt: now, category: category))
    context.insert(
      IndulgenceOccurrenceRecord(
        id: outsideID, categoryID: category.id,
        instant: ISO8601DateFormatter().date(from: "2026-10-31T23:00:00Z")!,
        localDay: LocalDay(year: 2026, month: 11, day: 1)!,
        timeZoneIdentifier: "Europe/Paris", utcOffsetSeconds: 3_600,
        createdAt: now, updatedAt: now, category: category))
    try context.save()

    let october = try await store.monthSnapshot(for: MonthID(year: 2026, month: 10)!)
    let november = try await store.monthSnapshot(for: MonthID(year: 2026, month: 11)!)
    let december = try await store.monthSnapshot(for: MonthID(year: 2026, month: 12)!)

    #expect(october.occurrences.map(\.id) == [insideID])
    #expect(october.categories.contains { $0.id == category.id && !$0.isActive })
    #expect(november.occurrences.map(\.id) == [outsideID])
    #expect(november.categories.contains { $0.id == category.id && !$0.isActive })
    #expect(!december.categories.contains { $0.id == category.id })
  }

  @Test
  func dayHistoryRejectsMissingCategoryAndOrdersEqualInstantsByIdentity() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(modelContainer: container, dependencies: dependencies())
    let context = ModelContext(container)
    let day = LocalDay(year: 2026, month: 10, day: 28)!
    let category = IndulgenceCategoryRecord(
      id: UUID(), name: "Tea", normalizedName: "tea", symbolName: "cup.and.saucer",
      sortOrder: 10, isBuiltIn: false, isActive: false, createdAt: now, updatedAt: now)
    let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    context.insert(category)
    for id in [secondID, firstID] {
      context.insert(
        IndulgenceOccurrenceRecord(
          id: id, categoryID: category.id, instant: now, localDay: day,
          timeZoneIdentifier: newYork.identifier, utcOffsetSeconds: -14_400,
          createdAt: now, updatedAt: now, category: category))
    }
    try context.save()

    #expect(try await store.dayHistory(for: day).occurrences.map(\.id) == [firstID, secondID])

    let orphanID = UUID()
    context.insert(
      IndulgenceOccurrenceRecord(
        id: UUID(), categoryID: orphanID, instant: now, localDay: day,
        timeZoneIdentifier: newYork.identifier, utcOffsetSeconds: -14_400,
        createdAt: now, updatedAt: now, category: nil))
    try context.save()
    await expectError(.corruptedData) { _ = try await store.dayHistory(for: day) }
  }

  @Test
  func dayHistoryRejectsDuplicateCategoryIdentity() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(modelContainer: container, dependencies: dependencies())
    let context = ModelContext(container)
    let duplicateID = UUID()
    for name in ["Tea", "Coffee"] {
      context.insert(
        IndulgenceCategoryRecord(
          id: duplicateID, name: name, normalizedName: name.lowercased(),
          symbolName: "cup.and.saucer", sortOrder: 10, isBuiltIn: false, isActive: true,
          createdAt: now, updatedAt: now))
    }
    try context.save()

    await expectError(.corruptedData) {
      _ = try await store.dayHistory(for: LocalDay(year: 2026, month: 10, day: 28)!)
    }
  }

  @Test
  func myDayReadIsAtomicWeekBoundedOrderedAndUsesCurrentOfferingSemantics() async throws {
    let store = try makeStore()
    try await store.prepare()
    _ = try await store.ensurePlan(for: week)
    let daily = try await store.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let custom = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Read", frequency: .custom(daysPerWeek: 3)!))
    _ = try await store.reorderGoals(in: week, orderedIDs: [custom.id, daily.id])
    let wednesday = LocalDay(year: 2026, month: 10, day: 28)!
    let thursday = LocalDay(year: 2026, month: 10, day: 29)!
    let customToday = try await store.recordCheckoff(goalID: custom.id, on: wednesday)
    _ = try await store.recordCheckoff(goalID: custom.id, on: thursday)
    let todayCheckoff = try await store.recordCheckoff(goalID: daily.id, on: wednesday)
    let candyID = BuiltInIndulgenceCategories.all[2].id
    _ = try await store.recordIndulgence(categoryID: candyID)

    let snapshot = try await store.myDaySnapshot(for: wednesday)

    #expect(snapshot.day == wednesday)
    #expect(snapshot.week == week)
    #expect(snapshot.goals.map(\.id) == [custom.id, daily.id])
    #expect(Set(snapshot.todayCheckoffs.map(\.id)) == [customToday.id, todayCheckoff.id])
    #expect(Set(snapshot.weekCheckoffs.map(\.localDay)) == [wednesday, thursday])
    #expect(snapshot.categories.map(\.name) == BuiltInIndulgenceCategories.all.map(\.name))
    #expect(snapshot.todayOccurrences.map(\.categoryID) == [candyID])

    _ = try await store.removeGoal(id: daily.id, effectiveOn: wednesday)
    #expect(try await store.myDaySnapshot(for: wednesday).goals.map(\.id) == [custom.id])
    #expect(try await store.dayHistory(for: wednesday).goals.map(\.id).contains(daily.id))
  }

  @Test
  func weekHistoryReadIsAtomicOrderedNonMaterializingAndIncludesRelevantCategories() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let store = CadenceStore(modelContainer: container, dependencies: dependencies())
    try await store.prepare()
    #expect(try await store.plan(for: week) == nil)

    let candyID = BuiltInIndulgenceCategories.all[2].id
    let dessertsID = BuiltInIndulgenceCategories.all[4].id
    _ = try await store.recordIndulgence(categoryID: candyID)

    let context = ModelContext(container)
    let categories = try context.fetch(FetchDescriptor<IndulgenceCategoryRecord>())
    try #require(categories.first(where: { $0.id == candyID })).isActive = false
    try #require(categories.first(where: { $0.id == dessertsID })).isActive = false
    try context.save()

    let snapshot = try await store.weekSnapshot(for: week)

    #expect(snapshot.plan == nil)
    #expect(try await store.plan(for: week) == nil)
    #expect(snapshot.occurrences.map { $0.categoryID } == [candyID])
    #expect(snapshot.categories.contains(where: { $0.id == candyID && !$0.isActive }))
    #expect(!snapshot.categories.contains(where: { $0.id == dessertsID }))
    #expect(
      snapshot.categories.filter { $0.isActive }.map { $0.name }
        == BuiltInIndulgenceCategories.all.prefix(4).map { $0.name }.filter { $0 != "Candy" })
  }

  @Test
  func planningEnforcesIdentityNormalizationOrderingAndHistoricalImmutability() async throws {
    let store = try makeStore()
    let first = try await store.ensurePlan(for: week)
    let repeated = try await store.ensurePlan(for: week)
    #expect(first.id == repeated.id)

    let walk = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "  Walk  ", frequency: .daily)
    )
    #expect(walk.name == "Walk")
    #expect(walk.activeFrom == LocalDay(year: 2026, month: 10, day: 28))
    #expect(
      try await store.dayHistory(for: LocalDay(year: 2026, month: 10, day: 27)!).goals.isEmpty
    )
    await expectError(.duplicateGoalName) {
      _ = try await store.addGoal(
        to: self.week,
        configuration: GoalConfiguration(name: "wAlK", frequency: .weekly)
      )
    }
    await expectError(.blankGoalName) {
      _ = try await store.addGoal(
        to: self.week,
        configuration: GoalConfiguration(name: " \n ", frequency: .weekly)
      )
    }

    let read = try #require(try await store.plan(for: week))
    #expect(read.goals.map(\.id) == [walk.id])

    let historicalStore = try makeStore(
      instant: ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")!)
    await expectError(.immutablePlan) {
      _ = try await historicalStore.ensurePlan(for: self.week)
    }
  }

  @Test
  func goalEditingEnforcesNameBoundaryAndPreservesIdentityCheckoffsAndOrder() async throws {
    let store = try makeStore()
    _ = try await store.ensurePlan(for: week)
    let sixtyCharacters = String(repeating: "🌿", count: 60)
    let first = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "  \(sixtyCharacters)  ", frequency: .daily))
    #expect(first.name == sixtyCharacters)
    #expect(first.sortOrder == 0)

    await expectError(.goalNameTooLong) {
      _ = try await store.addGoal(
        to: self.week,
        configuration: GoalConfiguration(
          name: String(repeating: "a", count: 61), frequency: .weekly))
    }
    #expect(try await store.plan(for: week)?.goals.map(\.id) == [first.id])

    let day = LocalDay(year: 2026, month: 10, day: 28)!
    let checkoff = try await store.recordCheckoff(goalID: first.id, on: day)
    let updated = try await store.updateGoal(
      id: first.id,
      configuration: GoalConfiguration(name: "Evening walk", frequency: .custom(daysPerWeek: 4)!))

    #expect(updated.id == first.id)
    #expect(updated.lineageID == first.lineageID)
    #expect(updated.activeFrom == first.activeFrom)
    #expect(updated.sortOrder == first.sortOrder)
    #expect(updated.name == "Evening walk")
    #expect(updated.frequency == .custom(daysPerWeek: 4))
    #expect(try await store.dayHistory(for: day).checkoffs.map(\.id) == [checkoff.id])
  }

  @Test
  func removalUsesInclusiveHistoryWhileCurrentOfferingEndsImmediately() async throws {
    let store = try makeStore()
    _ = try await store.ensurePlan(for: week)
    let goal = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Stretch", frequency: .daily)
    )
    let wednesday = LocalDay(year: 2026, month: 10, day: 28)!
    _ = try await store.recordCheckoff(goalID: goal.id, on: wednesday)
    await expectError(.inactiveGoal) {
      _ = try await store.removeGoal(
        id: goal.id, effectiveOn: LocalDay(year: 2026, month: 10, day: 29)!)
    }
    let removed = try await store.removeGoal(id: goal.id, effectiveOn: wednesday)

    #expect(removed.activeThrough == wednesday)
    #expect(removed.wasHistoricallyActive(on: wednesday))
    #expect(!removed.isCurrentlyOffered)
    await expectError(.inactiveGoal) {
      _ = try await store.recordCheckoff(
        goalID: goal.id,
        on: LocalDay(year: 2026, month: 10, day: 29)!
      )
    }
    let history = try await store.dayHistory(for: wednesday)
    #expect(history.goals.map(\.id) == [goal.id])
    #expect(history.checkoffs.count == 1)
    await expectError(.inactiveGoal) {
      _ = try await store.removeGoal(id: goal.id, effectiveOn: wednesday)
    }
    await expectError(.inactiveGoal) {
      _ = try await store.updateGoal(
        id: goal.id,
        configuration: GoalConfiguration(name: "Changed", frequency: .weekly))
    }
    #expect(try await store.dayHistory(for: wednesday).goals.first?.activeThrough == wednesday)
    #expect(try await store.dayHistory(for: wednesday).goals.first?.name == "Stretch")
  }

  @Test
  func checkoffsEnforceDayUniquenessTargetAndExactRemoval() async throws {
    let store = try makeStore()
    _ = try await store.ensurePlan(for: week)
    let weekly = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Swim", frequency: .weekly)
    )
    let day = LocalDay(year: 2026, month: 10, day: 28)!
    let checkoff = try await store.recordCheckoff(goalID: weekly.id, on: day)
    #expect(checkoff.localDay == day)
    #expect(
      GregorianCalendarService(timeZone: newYork).localDay(containing: checkoff.instant) == day)
    #expect(checkoff.timeZoneIdentifier == "America/New_York")
    #expect(checkoff.utcOffsetSeconds == -14_400)
    await expectError(.duplicateCheckoff) {
      _ = try await store.recordCheckoff(goalID: weekly.id, on: day)
    }
    await expectError(.targetAlreadyMet) {
      _ = try await store.recordCheckoff(
        goalID: weekly.id,
        on: LocalDay(year: 2026, month: 10, day: 29)!
      )
    }
    #expect(try await store.removeCheckoff(goalID: weekly.id, on: day)?.id == checkoff.id)
    #expect(try await store.removeCheckoff(goalID: weekly.id, on: day) == nil)
  }

  @Test
  func carryForwardCopiesOrderedActiveGoalsWithStableLineage() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let sourceStore = CadenceStore(modelContainer: container, dependencies: dependencies())
    _ = try await sourceStore.ensurePlan(for: week)
    let daily = try await sourceStore.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Walk", frequency: .daily)
    )
    let custom = try await sourceStore.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Read", frequency: .custom(daysPerWeek: 3)!)
    )
    let ended = try await sourceStore.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Temporary", frequency: .weekly)
    )
    _ = try await sourceStore.removeGoal(
      id: ended.id,
      effectiveOn: LocalDay(year: 2026, month: 10, day: 28)!
    )
    _ = try await sourceStore.reorderGoals(in: week, orderedIDs: [custom.id, daily.id])
    let sourceBefore = try #require(try await sourceStore.plan(for: week))

    let sunday = ISO8601DateFormatter().date(from: "2026-11-01T16:00:00Z")!
    let store = CadenceStore(
      modelContainer: container, dependencies: dependencies(instant: sunday))
    let target = WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!

    let carried = try await store.carryForward(from: week, to: target)
    let repeated = try await store.carryForward(from: week, to: target)
    #expect(carried.id == repeated.id)
    #expect(carried.goals.map(\.name) == ["Read", "Walk"])
    #expect(carried.goals.map(\.lineageID) == [custom.lineageID, daily.lineageID])
    #expect(carried.goals.allSatisfy { $0.activeFrom == target.monday && $0.activeThrough == nil })
    #expect(Set(carried.goals.map(\.id)).isDisjoint(with: sourceBefore.goals.map(\.id)))
    #expect(try await store.plan(for: week) == sourceBefore)
  }

  @Test
  func resolvePlanCreatesEmptyFirstPlanAndReturnsExistingIdentity() async throws {
    let store = try makeStore()

    let created = try await store.resolvePlan(for: week)
    let repeated = try await store.resolvePlan(for: week)

    #expect(created.id == repeated.id)
    #expect(created.week == week)
    #expect(created.goals.isEmpty)
  }

  @Test
  func concurrentResolutionReturnsOnePlanIdentity() async throws {
    let store = try makeStore()
    let plans = try await withThrowingTaskGroup(of: WeeklyPlanSnapshot.self) { group in
      for _ in 0..<8 { group.addTask { try await store.resolvePlan(for: self.week) } }
      var results: [WeeklyPlanSnapshot] = []
      for try await plan in group { results.append(plan) }
      return results
    }
    #expect(Set(plans.map(\.id)).count == 1)
  }

  @Test
  func historicalMyDayReadNeverMaterializesAPlan() async throws {
    let store = try makeStore()
    let day = LocalDay(year: 2026, month: 10, day: 20)!
    let historicalWeek = WeekID(containing: day)!

    #expect(try await store.myDaySnapshot(for: day).goals.isEmpty)
    #expect(try await store.plan(for: historicalWeek) == nil)
  }

  @Test
  func existingTargetPlanRemainsAuthoritative() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let sourceStore = CadenceStore(modelContainer: container, dependencies: dependencies())
    _ = try await sourceStore.ensurePlan(for: week)
    _ = try await sourceStore.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let laterInstant = ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")!
    let laterStore = CadenceStore(
      modelContainer: container, dependencies: dependencies(instant: laterInstant))
    let target = WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!
    let existing = try await laterStore.ensurePlan(for: target)

    let resolved = try await laterStore.resolvePlan(for: target)

    #expect(resolved.id == existing.id)
    #expect(resolved.goals.isEmpty)
  }

  @Test
  func resolvePlanMaterializesEveryMissingWeekAndMyDayUsesTheCurrentResult() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let sourceStore = CadenceStore(modelContainer: container, dependencies: dependencies())
    _ = try await sourceStore.ensurePlan(for: week)
    let goal = try await sourceStore.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))

    let laterInstant = ISO8601DateFormatter().date(from: "2026-11-18T16:00:00Z")!
    let laterStore = CadenceStore(
      modelContainer: container, dependencies: dependencies(instant: laterInstant))
    let target = WeekID(monday: LocalDay(year: 2026, month: 11, day: 16)!)!

    let myDay = try await laterStore.myDaySnapshot(
      for: LocalDay(year: 2026, month: 11, day: 18)!)
    let resolved = try #require(try await laterStore.plan(for: target))

    #expect(resolved.goals.map(\.name) == ["Walk"])
    #expect(resolved.goals.map(\.lineageID) == [goal.lineageID])
    #expect(myDay.goals.map(\.name) == ["Walk"])
    #expect(
      try await laterStore.plan(
        for: WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!) != nil)
    #expect(
      try await laterStore.plan(
        for: WeekID(monday: LocalDay(year: 2026, month: 11, day: 9)!)!) != nil)
  }

  @Test
  func failedMultiWeekResolutionRollsBackTheCompleteChain() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let sourceStore = CadenceStore(modelContainer: container, dependencies: dependencies())
    _ = try await sourceStore.ensurePlan(for: week)
    _ = try await sourceStore.addGoal(
      to: week, configuration: GoalConfiguration(name: "Walk", frequency: .daily))
    let laterInstant = ISO8601DateFormatter().date(from: "2026-11-18T16:00:00Z")!
    let failingStore = CadenceStore(
      modelContainer: container,
      dependencies: dependencies(instant: laterInstant, beforeSave: { throw InjectedFailure() }))
    let target = WeekID(monday: LocalDay(year: 2026, month: 11, day: 16)!)!

    await expectError(.persistenceFailure) {
      try await failingStore.resolvePlan(for: target)
    }

    #expect(try await failingStore.plan(for: target) == nil)
    #expect(
      try await failingStore.plan(
        for: WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!) == nil)

    let retryStore = CadenceStore(
      modelContainer: container, dependencies: dependencies(instant: laterInstant))
    let retried = try await retryStore.resolvePlan(for: target)
    #expect(retried.goals.map(\.name) == ["Walk"])
  }

  @Test
  func sundayPlanningCanRemoveAnUpcomingUnstartedGoal() async throws {
    let sunday = ISO8601DateFormatter().date(from: "2026-11-01T04:30:00Z")!
    let store = try makeStore(instant: sunday)
    let upcoming = WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!
    _ = try await store.ensurePlan(for: upcoming)
    let goal = try await store.addGoal(
      to: upcoming,
      configuration: GoalConfiguration(name: "Walk", frequency: .daily)
    )

    _ = try await store.removeGoal(id: goal.id, effectiveOn: upcoming.monday)

    #expect(try await store.plan(for: upcoming)?.goals.isEmpty == true)
  }

  @Test
  func historicalCheckoffContextUsesTheEventDaysDSTOffset() async throws {
    let sundayBeforeFallback = ISO8601DateFormatter().date(from: "2026-11-01T04:30:00Z")!
    let store = try makeStore(instant: sundayBeforeFallback)
    let upcoming = WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!
    _ = try await store.ensurePlan(for: upcoming)
    let goal = try await store.addGoal(
      to: upcoming,
      configuration: GoalConfiguration(name: "Walk", frequency: .daily)
    )

    let checkoff = try await store.recordCheckoff(goalID: goal.id, on: upcoming.monday)

    #expect(checkoff.localDay == upcoming.monday)
    #expect(
      GregorianCalendarService(timeZone: newYork).localDay(containing: checkoff.instant)
        == upcoming.monday)
    #expect(checkoff.utcOffsetSeconds == -18_000)
  }

  @Test
  func failedCarryForwardRollsBackTheWholeDestination() async throws {
    let calls = Mutex(0)
    let sunday = ISO8601DateFormatter().date(from: "2026-11-01T16:00:00Z")!
    let store = try makeStore(
      instant: sunday,
      beforeSave: {
        let shouldFail = calls.withLock { count in
          count += 1
          return count == 3
        }
        if shouldFail { throw InjectedFailure() }
      })
    _ = try await store.ensurePlan(for: week)
    _ = try await store.addGoal(
      to: week,
      configuration: GoalConfiguration(name: "Walk", frequency: .daily)
    )
    let target = WeekID(monday: LocalDay(year: 2026, month: 11, day: 2)!)!

    await expectError(.persistenceFailure) {
      _ = try await store.carryForward(from: self.week, to: target)
    }

    #expect(try await store.plan(for: target) == nil)
    #expect(try await store.plan(for: week)?.goals.count == 1)
  }

  @Test
  func indulgenceRemovalUsesPreservedDayAndDeterministicLatestOrdering() async throws {
    let store = try makeStore()
    try await store.prepare()
    let category = try #require(
      (try await store.daySnapshot(for: LocalDay(year: 2026, month: 10, day: 28)!)).categories.first
    )
    let first = try await store.recordIndulgence(categoryID: category.id)
    let second = try await store.recordIndulgence(categoryID: category.id)
    let expected = [first, second].max { $0.id.uuidString < $1.id.uuidString }!

    let removed = try await store.removeLatestIndulgence(
      categoryID: category.id, on: first.localDay)
    #expect(removed?.id == expected.id)
    #expect(try await store.dayHistory(for: first.localDay).occurrences.count == 1)
    _ = try await store.removeLatestIndulgence(categoryID: category.id, on: first.localDay)
    #expect(
      try await store.removeLatestIndulgence(categoryID: category.id, on: first.localDay) == nil)
  }

  @Test
  func currentDayIndulgenceRemovalRejectsAStaleDisplayedDay() async throws {
    let store = try makeStore()
    try await store.prepare()
    let category = BuiltInIndulgenceCategories.all[0]
    let occurrence = try await store.recordIndulgence(categoryID: category.id)
    let staleDay = LocalDay(year: 2026, month: 10, day: 27)!

    await expectError(.staleDay) {
      try await store.removeLatestIndulgence(categoryID: category.id, on: staleDay)
    }
    #expect(
      try await store.dayHistory(for: occurrence.localDay).occurrences.map(\.id) == [occurrence.id])
  }

  @Test
  func indulgenceRecordingCapturesInjectedPostDSTContext() async throws {
    let winterInstant = ISO8601DateFormatter().date(from: "2026-11-04T16:00:00Z")!
    let store = try makeStore(instant: winterInstant)
    try await store.prepare()

    let occurrence = try await store.recordIndulgence(
      categoryID: BuiltInIndulgenceCategories.all[0].id)

    #expect(occurrence.instant == winterInstant)
    #expect(occurrence.localDay == LocalDay(year: 2026, month: 11, day: 4))
    #expect(occurrence.timeZoneIdentifier == newYork.identifier)
    #expect(occurrence.utcOffsetSeconds == -18_000)
    #expect(occurrence.createdAt == winterInstant)
    #expect(occurrence.updatedAt == winterInstant)
  }

  @Test
  func prepareReconcilesBuiltInSymbolsWithoutChangingArchivedStateOrHistory() async throws {
    let container = try CadenceModelContainerFactory.makeInMemoryContainer()
    let context = ModelContext(container)
    let builtIn = BuiltInIndulgenceCategories.all[0]
    let originalDate = now.addingTimeInterval(-100)
    let occurrenceDay = LocalDay(year: 2026, month: 10, day: 27)!
    let occurrenceID = UUID()
    let archived = IndulgenceCategoryRecord(
      id: builtIn.id, name: builtIn.name, normalizedName: builtIn.normalizedName,
      symbolName: "circle", sortOrder: builtIn.sortOrder, isBuiltIn: true, isActive: false,
      createdAt: originalDate, updatedAt: originalDate)
    let occurrence = IndulgenceOccurrenceRecord(
      id: occurrenceID, categoryID: builtIn.id, instant: originalDate,
      localDay: occurrenceDay,
      timeZoneIdentifier: newYork.identifier, utcOffsetSeconds: -14_400,
      createdAt: originalDate, updatedAt: originalDate, category: archived)
    context.insert(archived)
    context.insert(occurrence)
    try context.save()

    let store = CadenceStore(modelContainer: container, dependencies: dependencies())
    try await store.prepare()

    let saved = try ModelContext(container).fetch(FetchDescriptor<IndulgenceCategoryRecord>())
    let reconciled = try #require(saved.first { $0.id == builtIn.id })
    #expect(reconciled.symbolName == builtIn.symbolName)
    #expect(reconciled.isActive == false)
    #expect(reconciled.createdAt == originalDate)
    #expect(
      try await store.dayHistory(for: occurrenceDay).occurrences.map(\.id) == [occurrenceID])
  }

  @Test
  func failedTransactionRollsBackBeforeLaterSuccess() async throws {
    let calls = Mutex(0)
    let store = try makeStore(beforeSave: {
      let shouldFail = calls.withLock { count in
        count += 1
        return count == 1
      }
      if shouldFail { throw InjectedFailure() }
    })

    await expectError(.persistenceFailure) {
      _ = try await store.ensurePlan(for: self.week)
    }
    #expect(try await store.plan(for: week) == nil)
    let successful = try await store.ensurePlan(for: week)
    #expect(try await store.plan(for: week)?.id == successful.id)
  }

  @Test
  func concurrentCallsPreservePlanGoalAndCheckoffInvariants() async throws {
    let store = try makeStore()
    let plans = try await withThrowingTaskGroup(of: WeeklyPlanSnapshot.self) { group in
      for _ in 0..<12 { group.addTask { try await store.ensurePlan(for: self.week) } }
      var results: [WeeklyPlanSnapshot] = []
      while let result = try await group.next() { results.append(result) }
      return results
    }
    #expect(Set(plans.map(\.id)).count == 1)

    let goalResults = await withTaskGroup(of: Result<PlannedGoalSnapshot, RepositoryError>.self) {
      group in
      for index in 0..<12 {
        group.addTask {
          do {
            return .success(
              try await store.addGoal(
                to: self.week,
                configuration: GoalConfiguration(
                  name: index.isMultiple(of: 2) ? "Walk" : " walk ",
                  frequency: .daily
                )
              ))
          } catch let error as RepositoryError {
            return .failure(error)
          } catch {
            return .failure(.persistenceFailure)
          }
        }
      }
      var results: [Result<PlannedGoalSnapshot, RepositoryError>] = []
      while let result = await group.next() { results.append(result) }
      return results
    }
    let successes = goalResults.compactMap { try? $0.get() }
    #expect(successes.count == 1)
    #expect(
      goalResults.count(where: { if case .failure(.duplicateGoalName) = $0 { true } else { false } }
      ) == 11)

    let goal = try #require(successes.first)
    let day = LocalDay(year: 2026, month: 10, day: 28)!
    let checkoffResults = await withTaskGroup(
      of: Result<GoalCheckoffSnapshot, RepositoryError>.self
    ) {
      group in
      for _ in 0..<12 {
        group.addTask {
          do { return .success(try await store.recordCheckoff(goalID: goal.id, on: day)) } catch let
            error as RepositoryError
          { return .failure(error) } catch { return .failure(.persistenceFailure) }
        }
      }
      var results: [Result<GoalCheckoffSnapshot, RepositoryError>] = []
      while let result = await group.next() { results.append(result) }
      return results
    }
    #expect(checkoffResults.compactMap { try? $0.get() }.count == 1)
    #expect(try await store.daySnapshot(for: day).checkoffs.count == 1)
  }

  @Test
  func repositoryDataSurvivesFileBackedReopen() async throws {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "cadence-store-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Cadence.store")
    var planID: UUID?
    var goalID: UUID?
    let day = LocalDay(year: 2026, month: 10, day: 28)!

    do {
      let container = try CadenceModelContainerFactory.makeProductionContainer(url: url)
      let store = CadenceStore(modelContainer: container, dependencies: dependencies())
      try await store.prepare()
      planID = try await store.ensurePlan(for: week).id
      let goal = try await store.addGoal(
        to: week,
        configuration: GoalConfiguration(name: "Walk", frequency: .daily)
      )
      goalID = goal.id
      _ = try await store.recordCheckoff(goalID: goal.id, on: day)
      _ = try await store.recordIndulgence(categoryID: BuiltInIndulgenceCategories.all[2].id)
    }

    do {
      let container = try CadenceModelContainerFactory.makeProductionContainer(url: url)
      let reopened = CadenceStore(modelContainer: container, dependencies: dependencies())
      let plan = try #require(try await reopened.plan(for: week))
      let expectedGoalID = try #require(goalID)
      #expect(plan.id == planID)
      #expect(plan.goals.map(\.name) == ["Walk"])
      let myDay = try await reopened.myDaySnapshot(for: day)
      #expect(myDay.todayCheckoffs.map(\.plannedGoalID) == [expectedGoalID])
      #expect(myDay.weekCheckoffs.map(\.plannedGoalID) == [expectedGoalID])
      #expect(myDay.todayOccurrences.map(\.categoryID) == [BuiltInIndulgenceCategories.all[2].id])
    }
  }

  private func makeStore(
    instant: Date? = nil,
    beforeSave: @escaping @Sendable () throws -> Void = {}
  ) throws -> CadenceStore {
    CadenceStore(
      modelContainer: try CadenceModelContainerFactory.makeInMemoryContainer(),
      dependencies: dependencies(instant: instant, beforeSave: beforeSave)
    )
  }

  private func dependencies(
    instant: Date? = nil,
    beforeSave: @escaping @Sendable () throws -> Void = {}
  ) -> CadenceStoreDependencies {
    CadenceStoreDependencies(
      date: DateProvider { instant ?? self.now },
      timeZone: CurrentTimeZoneProvider { self.newYork },
      uuid: .live,
      beforeSave: beforeSave
    )
  }

  private func expectError<T: Sendable>(
    _ expected: RepositoryError,
    operation: @escaping @Sendable () async throws -> T
  ) async {
    do {
      _ = try await operation()
      Issue.record("Expected \(expected)")
    } catch let error as RepositoryError {
      #expect(error == expected)
    } catch {
      Issue.record("Unexpected error: \(error)")
    }
  }

  private func requireSendable<T: Sendable>(_ type: T.Type) {}
}

private struct InjectedFailure: Error {}
