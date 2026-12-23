# Cadence Product Requirements

## Product vision

Cadence is a lightweight personal wellness app that helps people find a sustainable rhythm in everyday life. It emphasizes consistency over perfection, awareness without judgment, flexible planning, and low-effort tracking.

## Core experience

### My Day

- Open the app to My Day by default.
- Show Goals first, divided into Today for Daily Goals and This Week for Weekly and Custom Goals, followed by iIndulged.
- Keep completed goals visible and allow their checkoffs to be reversed.
- Keep Weekly and Custom Goals available across the week until their targets are met, then retain their completed progress for the rest of the week.
- On first launch, show a calm empty Goals state linking to My Goals while keeping iIndulged usable.
- Show today's iIndulged counts while retaining timestamped occurrences for History.

### Weekly planning

- Provide a My Goals tab for setting intentions each Sunday for the upcoming Monday-through-Sunday week.
- Let the user add a short Goal name and select Daily, Weekly, or Custom frequency.
- Define Daily as once per day, Weekly as once at any point during the week, and Custom as completion on 2–6 days during the week.
- Carry Goals forward automatically so Monday still has a plan when Sunday Planning is skipped.
- Allow Goals to be added, renamed, rescheduled, or removed during an active week without rewriting prior History.
- Prevent Goal names that match after trimming and case-insensitive comparison within the same weekly plan.
- Add and edit Goals in a focused sheet; compare trimmed Goal names case-insensitively for duplicates.
- Allow manual Goal ordering and preserve that order within My Day's Today and This Week groups.
- Show gentle manageable-list guidance beginning at 8 Goals without imposing a hard limit.
- Limit Goal names to 60 characters and show a character count near the limit.
- Keep plans flexible so a missed day never feels like failure.

### Daily checkoffs

- Show the current day's planned Goals clearly.
- Let the user mark an item complete with one tap.
- Reflect weekly progress without punitive streaks or warnings.

### iIndulged

- Let the user quickly log something they chose to enjoy from My Day. The feature treats occasional indulgence as normal and makes frequency visible without judging any single choice.
- Begin with Junk Food, Unhealthy Snacks, Candy, Alcohol, and Desserts.
- Show each active type with an icon, name, minus control, today’s count, and plus control. An archived type with occurrences today has a minus control for corrections.
- Treat one plus tap as one timestamped occurrence; minus removes the most recent occurrence for that category today.
- Manage custom types from My Day. Adding a type makes it available for quick logging. Renaming updates its label throughout History. Archiving stops new logging and keeps existing entries, including the option to correct today’s count from My Day.
- Keep logging fast, neutral, and free of guilt-inducing language.

### History

- Open to the current Monday-through-Sunday week and allow switching between Week and calendar Month.
- Show Goal results as plain completed-of-target counts without percentages.
- Show every active iIndulged category, including zero counts; include an archived category only when the selected period contains one of its occurrences, without previous-period comparisons.
- Allow navigation to prior periods, day and week drill-down, and a Today action; do not expose future periods.
- Allow correction of past Goal checkoffs using the selected plan's recorded time-zone context and removal of individual past iIndulged occurrences with a 10-second, Day-scoped Undo and explicit accessible deletion action.
- Help the user notice patterns across Goals and indulgence occurrences.
- Favor understandable summaries over dense analytics.

## Initial scope

- Native iPhone app built with SwiftUI for portrait use on iOS 27 or later.
- Local-only SwiftData storage in V1, designed for a separately approved future CloudKit sync feature.
- Weekly plans, daily Goal completion records, the initial iIndulged categories and occurrences, and history.
- Calm empty states and encouraging copy.
- Three primary tabs: My Day, My Goals, and History.

## Out of scope for the first version

- Social features, leaderboards, and competitive challenges.
- Punitive streak mechanics or failure alerts.
- Calorie counting or detailed medical tracking.
- Cloud sync, account creation, and third-party integrations unless added later.

## Success criteria

- Sunday planning feels quick and approachable.
- A daily Goal can be checked off in one tap.
- An indulgence can be logged in only a few seconds.
- History makes patterns visible without judgment.
- The overall experience feels light enough to use consistently.
