import SwiftUI

struct ContentView: View {
  @State private var selection = PrimaryTab.myDay
  @State private var planningRevision = 0
  @State private var historyRevision = 0
  @State private var categoryRevision = 0
  let dependencies: AppDependencies

  var body: some View {
    TabView(selection: $selection) {
      Tab(value: PrimaryTab.myDay) {
        MyDayView(
          repository: dependencies.dailyTracking,
          categories: dependencies.indulgenceCategories,
          date: dependencies.date,
          timeZone: dependencies.timeZone,
          planningRevision: planningRevision,
          onCategoriesChanged: {
            categoryRevision += 1
            historyRevision += 1
          },
          onOpenGoals: { selection = .myGoals }
        )
      } label: {
        Label("My Day", systemImage: "sun.max")
      }

      Tab(value: PrimaryTab.myGoals) {
        MyGoalsView(
          repository: dependencies.planning,
          date: dependencies.date,
          timeZone: dependencies.timeZone,
          onPlanChanged: { planningRevision += 1 }
        )
      } label: {
        Label("My Goals", systemImage: "target")
      }

      Tab(value: PrimaryTab.history) {
        HistoryView(
          repository: dependencies.history,
          date: dependencies.date,
          timeZone: dependencies.timeZone,
          planningRevision: planningRevision,
          historyRevision: historyRevision,
          categoryRevision: categoryRevision,
          onHistoryChanged: { historyRevision += 1 }
        )
      } label: {
        Label("History", systemImage: "clock.arrow.circlepath")
      }
    }
    .accessibilityIdentifier("app-ready")
  }
}

enum PrimaryTab: Hashable {
  case myDay
  case myGoals
  case history
}
