# Circa — Private, Offline-First Reproductive Health & Cycle Tracker

Circa is a private, offline-first Flutter application designed for menstrual cycle tracking, pregnancy tracking, postpartum recovery, and reproductive health management. Circa is built with a strict **zero-cloud, privacy-by-design** philosophy: all health data remains exclusively on the user's device in local storage with biometric lock and stealth disguise capabilities.

> For a full reference of domain terminology and app concepts (periods, cycles, phases, anchors, lochia, etc.), see [GLOSSARY.md](GLOSSARY.md).
>
> **Public Pages:** [Website](https://darshinigosalia.github.io/circa-flutter-app/) · [Privacy Policy](https://darshinigosalia.github.io/circa-flutter-app/privacy) · [Support & FAQ](https://darshinigosalia.github.io/circa-flutter-app/support)

---

## Table of Contents

1. [Architectural Overview](#architectural-overview)
2. [Supported Personas & Life Stages](#supported-personas--life-stages)
3. [Project Structure](#project-structure)
4. [Data Models & Schema](#data-models--schema)
5. [State Management & Persistence](#state-management--persistence)
6. [Core Computational Engines (`lib/utils`)](#core-computational-engines-libutils)
7. [Screen Architecture & Navigation Flows](#screen-architecture--navigation-flows)
8. [Multi-Period Calendar & Elastic Range Architecture](#multi-period-calendar--elastic-range-architecture)
9. [Privacy, Security & Stealth Capabilities](#privacy-security--stealth-capabilities)
10. [Charts & Visual Analytics](#charts--visual-analytics)
11. [Testing & Verification](#testing--verification)
12. [AI Agent & Developer Guidelines](#ai-agent--developer-guidelines)

---

## Architectural Overview

```
                      ┌─────────────────────────────────────────┐
                      │                main.dart                │
                      │  - Hive Init                            │
                      │  - App Lock Lifecycle (local_auth)      │
                      │  - ListenableBuilder(storageService)    │
                      └───────────────────┬─────────────────────┘
                                          │
                                          ▼
                      ┌─────────────────────────────────────────┐
                      │          Route Resolver Matrix          │
                      │         (lib/utils/route_resolver)      │
                      └───────────────────┬─────────────────────┘
                                          │
         ┌──────────────────┬─────────────┼─────────────┬──────────────────┐
         ▼                  ▼             ▼             ▼                  ▼
┌──────────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐
│  CycleHomeScreen │ │HomeTracking │ │PregnancyHome│ │Postpartum   │ │RecoveryHome │
│ (Periods / Bleed)│ │(No-Periods) │ │(Gestational)│ │(Lochia/Care)│ │ (Loss Care) │
└────────┬─────────┘ └──────┬──────┘ └──────┬──────┘ └──────┬──────┘ └──────┬──────┘
         │                  │             │             │                  │
         └──────────────────┴─────────────┼─────────────┴──────────────────┘
                                          │
                 ┌────────────────────────┴────────────────────────┐
                 ▼                                                 ▼
   ┌───────────────────────────┐                     ┌───────────────────────────┐
   │PeriodCalendarBottomSheet  │                     │       ChartsScreen        │
   │ - Multi-Period Management │                     │  - Symptom Frequencies    │
   │ - Elastic Range Picker    │                     │  - Cycle Length Trends    │
   │ - Contract / Expand Edit  │                     │  - Medication Adherence   │
   └─────────────┬─────────────┘                     └───────────────────────────┘
                 │
                 ▼
   ┌───────────────────────────┐
   │      StorageService       │  ◄─── Local Hive Boxes (No Cloud)
   │  - UserProfile / DayLogs  │
   │  - Multi-Cycle Extraction │
   │  - Dynamic Predictions    │
   └───────────────────────────┘
```

Circa uses a clean, unidirectional Flutter architecture:
- **Presentation Layer**: Material 3 Flutter widgets styled with custom warm editorial typography and palette (`CircaColors`).
- **Domain Layer**: Immutable data models with explicit JSON serialization and sentinel-guarded `copyWith` methods.
- **Service Layer**: `StorageService` (`ChangeNotifier`) acting as single source of truth over persistent [Hive](https://pub.dev/packages/hive) boxes.
- **Calculation Layer**: Pure functional math engines (`CycleMath`, `CycleExtractor`, `PregnancyMath`) separated from UI logic.
- **Clock Abstraction**: `AppClock` utility to ensure deterministic, testable cycle calculations.

---

## Supported Personas & Life Stages

Circa dynamically switches its entire user experience, calculations, and UI based on the user's active life stage:

| Persona Mode | Condition | Key Features & Calculations |
| :--- | :--- | :--- |
| **Regular Cycles** | `CycleType.periods` | Menstrual, Follicular, Ovulation, and Luteal phase calculations; dynamic cycle & period length predictions; fertile window estimation; multi-period calendar management. |
| **No Periods / Amenorrhea** | `CycleType.noPeriods` | Tailored for users on hormonal contraception, PCOS, or menopause. Tracks daily wellness, moods, symptoms, and basal temperature without forced menstruation predictions. |
| **Pregnancy** | `isPregnant == true` | Gestational age (weeks + days), current trimester milestones, estimated due date (EDD) countdown, pregnancy symptoms, prenatal appointments. |
| **Postpartum** | `pregnancyOutcome == postpartum` | Post-birth recovery tracker, lochia bleeding monitoring, mood and feeding tracking, postpartum checkup reminders. |
| **Recovery / Loss** | `pregnancyOutcome == recovery` | Gentle, respectful physical recovery and emotional tracking without baby or fertility prompts. |

---

## Project Structure

```
lib/
├── main.dart                      # App entry point, Hive bootstrap, biometric App Lock listener
├── models/                        # Immutable data models
│   ├── appointment.dart           # Healthcare appointment model
│   ├── cycle_type.dart            # CycleType enum (periods, noPeriods)
│   ├── day_log.dart               # Daily tracked log (bleeding, symptoms, BBT, intercourse, notes)
│   ├── medication.dart            # Prescription and supplement schedule & log
│   ├── onboarding_data.dart       # Ephemeral onboarding state container
│   ├── pregnancy_outcome.dart     # PregnancyOutcome enum (postpartum, recovery)
│   └── user_profile.dart          # Core user settings, anchor data, and cycle metadata
├── screens/                       # User interfaces
│   ├── charts/                    # FlChart-based visual analytics
│   │   ├── charts_cycles_tab.dart # Cycle duration history and bleeding duration graphs
│   │   ├── charts_medications_tab.dart # Medication compliance tracking
│   │   ├── charts_screen.dart     # Adaptive multi-tab charts coordinator
│   │   └── charts_symptoms_tab.dart # Symptom frequency and severity analysis
│   ├── common/                    # Shared reusable components
│   │   ├── circa_drawer.dart      # Navigation drawer with quick mode switcher & export
│   │   ├── coming_soon_screen.dart
│   │   └── components.dart        # CircaButton, CircaCard, CircaLogo, CircaChip
│   ├── home/                      # Persona-specific home dashboard screens
│   │   ├── cycle_home_screen.dart # Daily cycle dashboard, infinite date slider, 2x2 metrics grid
│   │   ├── home_tracking_screen.dart # Non-menstruating daily log and wellness dashboard
│   │   ├── period_calendar_bottom_sheet.dart # 80%-height elastic range & multi-period calendar
│   │   ├── postpartum_home_screen.dart # Postpartum recovery and lochia tracker
│   │   ├── pregnancy_home_screen.dart  # Trimester progression, gestational week counter
│   │   └── recovery_home_screen.dart   # Gentle recovery home screen
│   ├── onboarding/                # Multi-branch onboarding questionnaire
│   │   ├── date_entry_screen.dart # Period date range picker using PeriodCalendarBottomSheet
│   │   ├── fertile_opt_in_screen.dart
│   │   ├── gestation_date_screen.dart
│   │   ├── intro_screen.dart
│   │   ├── np_anchor_screen.dart
│   │   ├── np_hormones_screen.dart
│   │   ├── np_med_prompt_screen.dart
│   │   ├── np_symptoms_screen.dart
│   │   ├── pregnancy_question_screen.dart
│   │   └── track_fork_screen.dart
│   ├── settings/                  # User preferences, security, and mode management
│   │   ├── settings_screen.dart   # Notification toggles, pregnancy switcher, data export
│   │   └── stealth_mode_screen.dart # Alternate app icons and decoy shortcut creator
│   └── track/                     # Daily tracking workflows
│       ├── add_appointment_modal.dart # Schedule healthcare appointments
│       ├── add_medication_modal.dart  # Configure medications, doses, and schedules
│       ├── forgot_period_screen.dart  # Graceful recovery for unknown LMP
│       ├── med_track_screen.dart      # Medication daily checklist
│       ├── symptoms_sub_screen.dart   # Comprehensive symptom & flow selector
│       └── track_hub_screen.dart      # Daily logging hub
├── services/
│   └── storage_service.dart       # Hive database persistence, prediction updates, deletion & notifications
├── theme/
│   └── colors.dart                # CircaColors design tokens, typography, and theme data
└── utils/
    ├── app_clock.dart             # Mockable system clock for predictable time calculations
    ├── cycle_extractor.dart       # Multi-cycle partitioning and statistical averaging
    ├── cycle_math.dart            # Mathematical formulas for cycle phases, ovulation, and windows
    ├── pregnancy_math.dart        # Gestational age, trimester, and due date calculation
    └── route_resolver.dart        # Root route dispatcher matching UserProfile to Home screen
```

---

## Data Models & Schema

### `UserProfile` (`lib/models/user_profile.dart`)
Stores overall user configuration and cycle settings:
- `cycleType`: Enum (`CycleType.periods` or `CycleType.noPeriods`).
- `lastPeriod`: DateTime of the latest recorded period start anchor.
- `cycleLengthInDays`: Current predicted or user-set cycle length (defaults to 28).
- `periodLengthInDays`: Current predicted or user-set period length (defaults to 4).
- `showFertility`: Boolean flag indicating if ovulation / fertile windows should be visible.
- `isPregnant`: Boolean flag for active pregnancy mode.
- `pregnancyOutcome`: Optional enum (`postpartum`, `recovery`).
- `hormones`, `symptomsToTrack`, `trackMeds`: Preferences for non-period and postpartum modes.

### `DayLog` (`lib/models/day_log.dart`)
Stores daily observations, indexed by date key (`YYYY-MM-DD`):
- `date`: Midnight-normalized `DateTime`.
- `loggedAt`: `DateTime` timestamp of when the log was created or last saved.
- `periodStarted`: `bool` indicating period started on this date.
- `periodEnded`: `bool` indicating period ended on this date.
- `bleedingFlowLevel`: String (`Light`, `Moderate`, `Heavy`, `Medium`, `Unspecified`).
- `bleedingFlowColour`: String (`Bright red`, `Dark red`, `Brown`, `Pink`, etc.).
- `dischargeAmount` & `dischargeColour`: Vaginal discharge characteristics.
- `symptoms`: Map of symptom name to severity (`{'Cramps': 'Moderate', 'Mood': 'Anxious'}`).
- `customSymptoms`: List of user-defined symptoms with custom notes.
- `notes`: Free-text notes (`String`, defaults to empty).
- `intercourseProtected`: Optional boolean (`true` = with protection, `false` = without, `null` = not logged).
- `contraceptionType`: Optional string (`IUD`, `Pill`, `Condom`, `Implant`, etc.).
- `basalBodyTemperature`: Double precision temperature in °F or °C.
- `anomalousCycle` & `anomalousReason`: Allows excluding an irregular cycle from predictive averaging.

---

## State Management & Persistence

### Storage Architecture
Circa uses Hive key-value boxes initialized on app startup via `StorageService`:
- `_boxProfile`: Stores the singleton `UserProfile`.
- `_boxLogs`: Stores JSON-serialized `DayLog` objects keyed by `YYYY-MM-DD`.
- `_boxMedications`: Stores `Medication` definitions and dosage logs.
- `_boxAppointments`: Stores scheduled appointments.
- `_boxSettings`: Stores user preferences (reminders, discreet mode, app lock).

### Dynamic Prediction Re-calculation & Deletions
- `StorageService.saveLog(log)`: Saves a log, updates `lastPeriod` if `periodStarted` is modified, and re-computes predicted cycle and period lengths across all historical logs.
- `StorageService.deleteLog(date)`: Removes the `DayLog` for `date` from Hive and triggers immediate metric recalculation.
- `StorageService.seedFromOnboarding(profile)`: Iterates across the entire initial period range (`lastPeriod` through `lastPeriod + periodLengthInDays - 1`) writing `DayLog` entries with appropriate `periodStarted`, `periodEnded`, and flow levels.

---

## Core Computational Engines (`lib/utils`)

### 1. `CycleMath` (`lib/utils/cycle_math.dart`)
- `daysBetween(a, b)`: Normalized integer difference in calendar days.
- `getDayInCycle(lmp, today, cycleLength)`: 1-indexed day within the current cycle.
- `getNextPeriod(lmp, today, cycleLength)`: Finds the next future period start date.
- `getOvulationDay(cycleLength)`: Estimated at `cycleLength - 14`.
- `getPhase(dayInCycle, cycleLength, periodLength)`: Returns phase information:
  - **Menstrual**: Day 1 to `periodLength`
  - **Follicular**: Day `periodLength + 1` to `ovulationDay - 3`
  - **Ovulation (Fertile Window)**: Day `ovulationDay - 2` to `ovulationDay + 1`
  - **Luteal**: Post-ovulation until next period.
- `isFertileWindow(date, lmp, cycleLength)`: Returns `true` if date falls within the fertile window.
- `isOvulationDay(date, lmp, cycleLength)`: Returns `true` if date is the estimated ovulation day.
- `isPredictedPeriod(date, lmp, cycleLength, periodLength)`: Returns `true` if a future date falls within a predicted period window.
- `isRecordedPeriodDay(date, allLogs)`: Evaluates direct day logs and closed spans `[periodStarted -> periodEnded]` to determine if a date is a recorded period day.

### 2. `CycleExtractor` (`lib/utils/cycle_extractor.dart`)
- Analyzes chronological `DayLog` sequences to partition distinct menstrual cycles into `CycleData` objects.
- Computes predicted cycle and period lengths using median calculation over historical cycles.

### 3. `PregnancyMath` (`lib/utils/pregnancy_math.dart`)
- `getElapsedDays(lastPeriod, today)`: Days since conception / LMP anchor.
- `getWeeks(elapsedDays)` & `getDays(elapsedDays)`: Gestational age breakdown.
- `getTrimester(weeks)`: Trimester breakdown (`1–12`, `13–26`, `27+`).
- `getDueDate(lastPeriod)`: Standard 280-day gestational calculation.

---

## Screen Architecture & Navigation Flows

### Navigation Flow Matrix (`RouteResolver`)
```
UserProfile == null                               ──► IntroScreen (Onboarding)
UserProfile.pregnancyOutcome == postpartum         ──► PostpartumHomeScreen
UserProfile.pregnancyOutcome == recovery           ──► RecoveryHomeScreen
UserProfile.isPregnant == true
  ├── lastPeriod != null                           ──► PregnancyHomeScreen
  └── lastPeriod == null                           ──► GestationDateScreen (Onboarding)
UserProfile.cycleType == periods
  ├── lastPeriod != null                           ──► CycleHomeScreen (Daily Dashboard)
  └── lastPeriod == null                           ──► DateEntryScreen (Onboarding)
UserProfile.cycleType == noPeriods                 ──► HomeTrackingScreen
(fallback)                                         ──► IntroScreen
```

### Cycle Home Screen (`CycleHomeScreen`)
Functioning as the daily dashboard:
1. **App Bar & Header Actions**: Quick "Today" jump button and top-right Calendar icon button to open `PeriodCalendarBottomSheet`.
2. **Top Infinite Lazy Horizontal Date Slider**:
   - Bi-directional infinite scroll anchored at virtual center index ($O(1)$ memory virtualization).
   - Tapping a date updates the focused dashboard date without logging a period.
   - **Viewport-Aware "Back to Today" Button**: Dynamically appears when today scrolls out of the visible screen.
3. **Cycle Phase Display**: "Cycle Day X", current phase name, and descriptive guidance.
4. **2x2 Metrics Grid (`CircaCard`)**:
   - Last Period (Dates & Duration)
   - Next Period (Predicted Date & Countdown)
   - Last Fertile Window
   - Next Fertile Window
5. **Daily Action Bar**: `[ Track Symptoms ]` button opening `SymptomsSubScreen` for the focused date.

---

## Multi-Period Calendar & Elastic Range Architecture

`PeriodCalendarBottomSheet` (`lib/screens/home/period_calendar_bottom_sheet.dart`) provides an 80%-height modal bottom sheet for period logging, editing, and visualization:

### 1. Multi-Period Cycle Management
- **Month / Cycle Scoping**: Navigating between months dynamically loads the period range belonging to that specific month.
- **Distance-Aware Date Tapping**:
  - **Within Cycle ($\le 10$ days)**: Modifies the active period (expands, contracts, shifts start).
  - **Across Cycles ($> 10$ days)**: Begins a **new, separate period cycle** (e.g. logging Sep 1–5 preserves Aug 10–14 intact without stretching across intermediate weeks).
- **All-Period Visualization**: Highlights all recorded periods across historical and future calendar grids with continuous pill caps and background connecting bars.

### 2. Elastic Range Picker Interaction Model
- **Scenario A (Initial Tap)**: Tap Date $X \rightarrow$ `[X, null]` (1 day).
- **Scenario B (Expand Right)**: Tap Date $Y > X \rightarrow$ `[X, Y]`.
- **Scenario C (Expand Left)**: Tap Date $W < X \rightarrow$ `[W, X]`.
- **Scenario D (Contract)**: Tap Date $Y$ inside $[X, Z] \rightarrow$ contracts end to $Y$ (`[X, Y]`), automatically unlogging and removing dates $Y+1$ to $Z$ from Hive upon saving.
- **Scenario E (Shift Start / Deselect)**: Tap exact `rangeStart` $X \rightarrow$ shifts start to $X+1$; tapping exact single date deselects it.

### 3. Dual-Mode Operation
- **Home Dashboard Mode**: Accepts `StorageService` and persists `DayLog` entries directly upon confirmation.
- **Onboarding Mode (`returnRangeOnly: true`)**: Used in `DateEntryScreen` to select period start and end dates without saving early, returning a `DateTimeRange` and calculating `periodLengthInDays`.

---

## Privacy, Security & Stealth Capabilities

1. **Local-Only Storage**: Zero remote servers, zero analytics trackers, zero third-party sync.
2. **Biometric App Lock (`local_auth`)**:
   - Integrates Face ID / Touch ID / Device PIN.
   - Listens to app lifecycle states (`paused`, `inactive`, `resumed`) to re-lock immediately when backgrounded.
3. **Stealth Mode & Alternate Icons (`flutter_dynamic_icon`)**:
   - Enables changing the app icon and name to neutral disguises (Calculator, Notes, Weather, Clock).

---

## Charts & Visual Analytics

The `ChartsScreen` (`lib/screens/charts/`) integrates [`fl_chart`](https://pub.dev/packages/fl_chart) to render trends:
- **Symptoms Tab**: Historical frequency distributions and severity variations over time.
- **Cycles Tab**: Bar charts comparing cycle lengths against baseline, highlighting anomalous cycles and bleeding day counts.
- **Medications Tab**: Daily adherence percentages and schedule tracking.

---

## Testing & Verification

Circa features comprehensive automated test coverage spanning unit, widget, and end-to-end integration tests.

### Running Tests
```bash
flutter test
```

### Test Suite Breakdown
- `test/elastic_range_picker_test.dart`:
  - Elastic range state transitions (Scenarios A through E).
  - Multi-period creation across different months (`Aug 10–14` and `Sep 1–5`).
  - Period editing & contracting (unlogging removed days from Hive).
  - Storage persistence and `CycleExtractor` multi-cycle verification.
- `test/cycle_home_dashboard_test.dart`:
  - Layout rendering (top infinite date strip, phase header, 2x2 metrics grid, track button).
  - Infinite lazy horizontal date scrolling without memory leaks.
  - Viewport-aware "Back to Today" button behavior.
  - Track symptoms navigation for focused date.
- `test/cycle_logic_spec_test.dart`:
  - Full range seeding in `seedFromOnboarding`.
  - Phase math, ovulation estimation, and predicted window algorithms.
- `test/user_profile_test.dart`:
  - End-to-end onboarding flow (Scenarios A & B) with `PeriodCalendarBottomSheet` date picking and Hive seeding.
- `test/track_hub_period_toggle_test.dart`:
  - Period started and ended button toggling and unlogging in TrackHub.
- `test/track_hub_date_strip_test.dart`:
  - TrackHub date strip selection and calendar dialog integration.
- `test/widget_test.dart`:
  - IntroScreen initial display and navigation.

---

## AI Agent & Developer Guidelines

1. **Preserve Sentinel Pattern in `copyWith`**:
   - When modifying data models (`UserProfile`, `DayLog`), never use plain `field ?? this.field` for nullable properties. Always use `Object? field = _sentinel` to allow explicit `null` updates.

2. **Date Normalization**:
   - Always normalize dates to midnight (`DateTime(d.year, d.month, d.day)`) before comparing timestamps or using as keys.
   - Use `StorageService.dateKey(date)` (`YYYY-MM-DD`) for storage consistency.

3. **Time Determinism via `AppClock`**:
   - Never call `DateTime.now()` directly in domain logic or screens. Use `AppClock.now()` to ensure all cycle calculations are testable.

4. **Multi-Period Integrity**:
   - When saving or editing period ranges, ensure dates outside the new range are cleaned up with `storage.deleteLog()` unless they contain other observations (notes, symptoms, meds), and preserve other distinct cycle ranges.
