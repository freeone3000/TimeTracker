# TimeTracker

A single-purpose iOS time clock: one big CLOCK IN / CLOCK OUT button, a per-day
summary of the browsed week, and CSV export via the share sheet.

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
10. An hourly rate field sits in the week header between the date range and the
    share button. It is clickable text that becomes editable on tap, defaults to
    $100, and persists once changed.
11. Each week's summary ends with earnings computed from that rate.

## Build & test

```sh
# Build the app
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'generic/platform=iOS Simulator' build

# Build app + tests
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'generic/platform=iOS Simulator' build-for-testing

# Run tests (needs a working simulator device, see caveat below)
xcodebuild -project TimeTracker.xcodeproj -scheme TimeTracker \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Toolchain as of the last update: Xcode 26.6, iOS 26.5 SDK, Swift 6.3.
Deployment target iOS 18.0; Swift language mode 6 with
`SWIFT_STRICT_CONCURRENCY=complete` and `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`.

**Caveat on this machine:** `CoreSimulator` is out of date relative to Xcode
("Current version 1051.54.0 is older than build version 1051.55.0"), so no
simulator devices are listed and `test` cannot run there. A reboot or Xcode
re-install usually clears it. Until then, the logic suites (everything outside
`Views/`) can be run on macOS by copying `TimeTracker/{Models,Services}` and
`TimeTrackerTests` into a throwaway SwiftPM package and running `swift test` —
last verified that way with 33/33 passing. Those suites cover real SwiftData
fetches against an in-memory store, so they catch predicate breakage without a
simulator; only the SwiftUI layer is untested there.

## Project layout

The Xcode project uses **file-system-synchronized groups**
(`PBXFileSystemSynchronizedRootGroup`), so files added under `TimeTracker/` or
`TimeTrackerTests/` are picked up automatically — `project.pbxproj` does not
list individual sources and normally needs no edits.

```
TimeTracker/
  TimeTrackerApp.swift      @main; owns the single ModelContainer
  Models/
    TimeEntry.swift         @Model: start, optional end, plus shared predicates
  Services/
    TimeClock.swift         clock in/out/toggle state machine over a ModelContext
    TimeSummary.swift       pure date math: weeks, per-day totals, formatting
    CSVExport.swift         CSV text + the Transferable used by ShareLink
    Earnings.swift          hourly rate storage/format/parse + money math
  Views/
    ClockView.swift         root screen: big button, live timer, week navigation
    WeekSummaryView.swift   per-day rows, rate field, earnings, CSV share
    HourlyRateField.swift   tap-to-edit rate text backed by @AppStorage
    DayDetailView.swift     spans touching one day; add / edit / delete
    EntryEditorView.swift   add & edit sheet for a single span
TimeTrackerTests/
  TimeSummaryTests.swift        date math, formatting, CSV
  TimeClockTests.swift          clock state machine over an in-memory store
  TimeEntryPredicateTests.swift every shared predicate, fetched for real
  EarningsTests.swift           money rounding, rate parsing and display
```

## Architecture and conventions

- **SwiftUI + SwiftData**, no third-party dependencies.
- **`Views/` holds no business logic.** Date math, totals, formatting, CSV, and
  the clock state machine live in `Services/` as plain types with injectable
  `Calendar` and `now`, which is what makes them testable. Keep it that way.
- **Persistence is a single `TimeEntry` model.** An entry with `end == nil` is
  the open (currently clocked-in) span. `TimeClock` enforces at most one open
  entry and repairs strays by closing them at their own start.
- **Queries are scoped, not filtered in memory.** `WeekSummaryView` and
  `DayDetailView` build their `@Query` from the interval passed to `init`, using
  `TimeEntry.overlapping(_:)`.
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
- **Money is `Decimal`, never `Double`.** `Earnings.amount(for:hourlyRate:)`
  converts to `Decimal` and rounds half-up to cents so totals do not drift.
  The rate itself is a `Double` only because `@AppStorage` requires one.
- **The hourly rate lives in `UserDefaults`** under `HourlyRate.storageKey`,
  read via `@AppStorage` wherever needed rather than passed down. Default
  `HourlyRate.defaultValue` = 100. Currency follows the user's locale, falling
  back to USD. Input parsing is lenient (symbol, spaces, grouping, either
  decimal separator) and rejects negatives by keeping the previous rate.
- **The main screen must not scroll on a 6.1" phone, and the button pays for it.**
  The summary rows keep their full, comfortable size (two lines, 12 pt vertical
  padding); the clock button is the sole flexible element
  (`minHeight: 104, maxHeight: 240`) and shrinks to whatever is left over. Do not
  claw space back by shrinking summary rows — that was tried and explicitly
  rejected. The `ScrollView` with `.frame(minHeight: proxy.size.height)` is only
  a safety valve for short screens and large Dynamic Type. Budget on a 15 Pro:
  ~715 pt usable, of which the summary takes ~497 (the header lost its caption
  but gained an earnings row), the status line 52, and spacing/padding 40,
  leaving the button ~126. Anything new added to this screen
  comes out of the button, so check that budget before adding.
- **Live values tick via `TimelineView`**, once a second for the running clock
  and the current week; past weeks refresh hourly.
- **Errors surface to the user.** Clock actions route failures into an alert
  rather than being swallowed.

## CSV format

RFC 4180 style: CRLF line endings, minimal quoting, one row per day of the
week plus a `Total` row.

```
Date,Weekday,Hours (Decimal),Earnings
2026-08-10,Monday,0.00,0.00
...
Total,,8.50,850.00
```

Dates are `yyyy-MM-dd` (POSIX locale, sortable); weekday names are localized.
Earnings are unformatted numbers with no currency symbol so spreadsheets parse
them. The suggested file name is `timesheet-week-of-<first-day>.csv`.

## Signing

Bundle identifiers are `com.freeone3000.TimeTracker` and
`…TimeTrackerTests`, with automatic signing and no development team set — set
`DEVELOPMENT_TEAM` in Xcode before running on a device.

## Not implemented

Deliberately out of scope so far: notes/projects per entry, editing across week
boundaries from the week screen, iCloud sync, widgets, and CSV *import*.
