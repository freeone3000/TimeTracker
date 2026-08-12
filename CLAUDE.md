# TimeTracker

A single-purpose iOS time clock: one big CLOCK IN / CLOCK OUT button, a per-day
summary of the browsed week for the selected project, and CSV export via the
share sheet.

**Keep this file up to date.** Whenever the architecture, build commands,
requirements, or conventions below change, update this document in the same
change. (This instruction included — do not drop it.)

## Requirements

These are the product requirements as stated by the user, in order:

1. iOS app using native Swift frameworks and good programming practices.
2. One prominent button reading **CLOCK IN** or **CLOCK OUT** depending on state.
3. Store every time extent during which the user is clocked in.
4. Show a per-day summary for the week. *(Originally "in both fractional hours
   and `hh:mm`"; superseded by requirement 9 — decimal hours only.)*
5. Export that summary as CSV through the system share sheet.
6. Browse other weeks: back in time via a top-left control, forward via top-right.
7. Tapping a day row shows every span logged for that day, and allows manual
   adjustment, deletion, and addition of spans.
8. The main screen must fit on an iPhone 15 Pro without scrolling. The space
   comes out of the clock button specifically — the daily summary rows keep
   their original size.
9. Show decimal time only — no `hh:mm` durations anywhere.
10. ~~An hourly rate field in the week header.~~ *(Withdrawn — see 12.)*
11. ~~Earnings computed from that rate at the end of each week's summary.~~
    *(Withdrawn — see 12.)*
12. No hourly rate and no earnings anywhere: the screen has no room for them.
13. Track multiple projects individually. Every entry belongs to exactly one
    project, and the summary, day detail and CSV export cover the selected
    project only. The selector must not crowd any existing control — it lives in
    the navigation bar's title, between the two week chevrons.

## Build & test

```sh
# Build the app
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'generic/platform=iOS Simulator' build

# Build app + tests
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'generic/platform=iOS Simulator' build-for-testing

# Run tests
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Toolchain as of the last update: Xcode 26.6, iOS 26.5 SDK, Swift 6.3.
Deployment target iOS 18.0; Swift language mode 6 with
`SWIFT_STRICT_CONCURRENCY=complete` and `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`.

The `CoreSimulator`-out-of-date problem that used to block `test` on this
machine is **gone**: simulators list normally and the suite runs there (last
verified 43/43 on an iOS 26.5 iPhone 17). If it ever returns, the logic suites
(everything outside `Views/`) can be run on macOS by copying
`TimeTracker/{Models,Services}` and `TimeTrackerTests` into a throwaway SwiftPM
package and running `swift test`.

To look at the running app, install it on a booted simulator and screenshot it:

```sh
xcrun simctl boot 'iPhone 17'
xcrun simctl install booted <DerivedData>/Build/Products/Debug-iphonesimulator/TimeTracker.app
xcrun simctl launch booted com.freeone3000.TimeTracker
xcrun simctl io booted screenshot main.png
```

Note that `simctl` cannot tap: driving the UI needs accessibility permission for
`osascript`, which this machine does not currently grant.

## Project layout

The Xcode project uses **file-system-synchronized groups**
(`PBXFileSystemSynchronizedRootGroup`), so files added under `TimeTracker/` or
`TimeTrackerTests/` are picked up automatically — `project.pbxproj` does not
list individual sources and normally needs no edits.

```
TimeTracker/
  TimeTrackerApp.swift      @main; owns the ModelContainer, runs bootstrap()
  Models/
    TimeEntry.swift         @Model: start, optional end, projectID, predicates
    Project.swift           @Model: id, name, createdAt; name sanitising
  Services/
    TimeClock.swift         clock in/out/toggle state machine over a ModelContext
    ProjectStore.swift      project CRUD + the launch-time bootstrap invariant
    TimeSummary.swift       pure date math: weeks, per-day totals, formatting
    CSVExport.swift         CSV text + the Transferable used by ShareLink
  Views/
    ClockView.swift         root screen: big button, live timer, week navigation
    ProjectSelector.swift   title-bar project menu + the manage-projects sheet
    WeekSummaryView.swift   per-day rows, week total, CSV share
    DayDetailView.swift     spans touching one day; add / edit / delete
    EntryEditorView.swift   add & edit sheet for a single span
  Assets.xcassets/
    AppIcon.appiconset/     AppIcon.png — the single 1024×1024 iOS app icon
TimeTrackerTests/
  TimeSummaryTests.swift        date math, formatting, CSV, file-name slugs
  TimeClockTests.swift          clock state machine, including project handover
  TimeEntryPredicateTests.swift every shared predicate, fetched for real
  ProjectStoreTests.swift       bootstrap, naming, cascade delete, ordering
```

## Architecture and conventions

- **SwiftUI + SwiftData**, no third-party dependencies.
- **`Views/` holds no business logic.** Date math, totals, formatting, CSV, and
  the clock state machine live in `Services/` as plain types with injectable
  `Calendar` and `now`, which is what makes them testable. Keep it that way.
- **Persistence is two models: `TimeEntry` and `Project`.** An entry with
  `end == nil` is the open (currently clocked-in) span. `TimeClock` enforces at
  most one open entry *across all projects* and repairs strays by closing them at
  their own start.
- **Entries point at their project by `UUID`, not by relationship.**
  `TimeEntry.projectID` is a plain scalar so that `entry.projectID == target` is
  something SwiftData can always translate; `entry.project?.id == target` is
  exactly the shape that fails at fetch time. The cost is that deletion does not
  cascade on its own — `ProjectStore.delete(_:)` removes the project's entries
  explicitly, and that behaviour is tested.
- **`projectID` is optional, and unassigned entries get adopted at launch.**
  Optionality is what lets a pre-projects store migrate with no mapping model.
  `ProjectStore.bootstrap()` runs from `TimeTrackerApp.init` (and again from
  `ClockView.task`, for previews): it creates the `General` project when none
  exists and assigns every orphan entry to the first project. Without it those
  entries match no project-scoped query and look deleted.
- **There is always at least one project.** `ProjectStore.delete(_:)` refuses to
  remove the last one, and `ClockView` re-points its stored selection whenever
  the project list changes, so a deleted selection cannot strand the screen.
- **Queries are scoped, not filtered in memory.** `WeekSummaryView` and
  `DayDetailView` build their `@Query` from the interval *and project* passed to
  `init`, using `TimeEntry.overlapping(_:project:)`.
- **The clock is one punch card, shared by all projects.** Clocking in on a
  project while another one is running closes that span at the same instant
  rather than tracking two at once, so no minute is ever double-counted.
  `ClockView`'s status line names the other project first, so the handover is
  never a surprise. `TimeClock.openEntry(for:)` is the project-scoped view of
  that single open entry.
- **Predicates are validated at fetch time, not compile time.** SwiftData throws
  `unsupportedPredicate` for expressions it cannot translate, and a throwing
  `@Query` renders as *empty* — which looks exactly like "saving does nothing."
  Force-unwrap (`entry.end!`) is one such unsupported expression; use
  `entry.end ?? sentinel` with the sentinel hoisted into a local, since the
  `#Predicate` macro only accepts captured values. Every shared predicate has a
  test in `TimeEntryPredicateTests` that fetches through a real store; add one
  for any new predicate rather than trusting that it compiles.
- **Durations are never negative.** `TimeEntry.duration(now:)` clamps, and
  `clockOut` clamps the end to at least the start.
- **Spans are split at midnight** when attributed to days, so an overnight shift
  credits each day only the time that actually elapsed in it. `DayDetailView`
  shows the crossing explicitly on affected rows.
- **Durations display as decimal hours, full stop.** `TimeInterval`'s
  `fractionalHoursText` (`8.50`) in `TimeSummary.swift` is the only duration
  format; there is deliberately no `hh:mm` variant. The one exception is
  `hoursMinutesSecondsText` (`1:02:05`), used solely for the live stopwatch while
  clocked in, because a ticking decimal reads as nonsense.
- **No money anywhere.** Hourly rate and earnings were built and then removed for
  lack of screen space; do not reintroduce a rate field, an earnings row or a
  currency column without the user asking for it again.
- **The project selector lives in the navigation bar's title.** Both bar edges
  are taken by the week chevrons and the content area's spare space belongs to
  the clock button, so the title slot is the only place a selector costs nothing.
  It is a `Menu` (`ToolbarItem(placement: .principal)`) whose content is a
  `Picker` over the projects plus New / Manage actions, capped at 200 pt wide so
  a long project name cannot push into the chevrons.
- **Only `ClockView` knows which project is selected.** It persists the choice as
  a `Project.id` string in `@AppStorage("SelectedProjectID")` (`@AppStorage`
  cannot hold a `UUID`) and passes the resolved `Project` down. Views below take
  a `projectID`; they never read the selection themselves.
- **The main screen must not scroll on a 6.1" phone, and the button pays for it.**
  The summary rows keep their full, comfortable size (two lines, 12 pt vertical
  padding); the clock button is the sole flexible element
  (`minHeight: 104, maxHeight: 240`) and shrinks to whatever is left over. Do not
  claw space back by shrinking summary rows — that was tried and explicitly
  rejected. The `ScrollView` with `.frame(minHeight: proxy.size.height)` is only
  a safety valve for short screens and large Dynamic Type. Budget on a 15 Pro:
  ~715 pt usable, of which the summary takes ~475 (the earnings row is gone), the
  status line 52, and spacing/padding 40, leaving the button ~148. Anything new
  added to this screen comes out of the button, so check that budget before
  adding — which is why the project selector went into the toolbar instead.
- **Live values tick via `TimelineView`**, once a second for the running clock
  and the current week; past weeks refresh hourly.
- **Dismissing the span editor saves; only Cancel discards.** Swiping the
  `EntryEditorView` sheet down or tapping outside it commits, in add mode as well
  as edit. The single exception is an add sheet the user never touched: its
  prefilled 9-to-5 is a suggestion, so an untouched form is dropped rather than
  becoming an eight-hour span. `opening` captures the initial values and
  `isModified` compares against them. Save and Cancel both set `isResolved` so
  the `onDisappear` fallback runs once at most.
- **The app icon is one full-bleed square PNG.** iOS applies its own rounded
  mask, so `AppIcon.png` must be 1024×1024, opaque, and edge-to-edge with no
  pre-rounded corners or transparent margin. The unprocessed source art is
  `icon.png` at the repo root; it arrived with its own rounding and white
  surround, which was cropped out before it became the asset.
- **Errors surface to the user.** Clock actions route failures into an alert
  rather than being swallowed.

## CSV format

RFC 4180 style: CRLF line endings, minimal quoting, one row per day of the
week plus a `Total` row. One export covers one project's week.

```
Date,Weekday,Hours (Decimal)
2026-08-10,Monday,0.00
...
Total,,8.50
```

Dates are `yyyy-MM-dd` (POSIX locale, sortable); weekday names are localized.
There is no project column — every row of a file belongs to the same project, so
the project is carried in the file name instead:
`timesheet-<project-slug>-week-of-<first-day>.csv`. `CSVExport.slug(_:)` lowers
the name and reduces any run of non-alphanumerics to a single hyphen; a name that
slugs to nothing (an emoji, say) falls back to plain `timesheet-week-of-…`.

## Signing

Bundle identifiers are `com.freeone3000.TimeTracker` and
`…TimeTrackerTests`, with automatic signing and no development team set — set
`DEVELOPMENT_TEAM` in Xcode before running on a device.

## Not implemented

Deliberately out of scope so far: notes per entry, moving an existing span
between projects, an all-projects combined view, editing across week boundaries
from the week screen, iCloud sync, widgets, and CSV *import*.
