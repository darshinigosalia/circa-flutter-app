# Circa — Private, Offline-First Reproductive Health & Cycle Tracker

Circa is a private, offline-first Flutter application designed for menstrual cycle tracking, pregnancy tracking, postpartum recovery, and reproductive health management. Circa is built with a strict **zero-cloud, privacy-by-design** philosophy: all health data remains exclusively on the user's device in local storage with biometric lock and stealth disguise capabilities.

---

## Table of Contents

1. [Architectural Overview](#architectural-overview)
2. [Supported Personas & Life Stages](#supported-personas--life-stages)
3. [Project Structure](#project-structure)
4. [Data Models & Schema](#data-models--schema)
5. [State Management & Persistence](#state-management--persistence)
6. [Core Computational Engines (`lib/utils`)](#core-computational-engines-libutils)
7. [Screen Architecture & Navigation Flows](#screen-architecture--navigation-flows)
8. [Privacy, Security & Stealth Capabilities](#privacy-security--stealth-capabilities)
9. [Charts & Visual Analytics](#charts--visual-analytics)
10. [Testing & Verification](#testing--verification)
11. [AI Agent & Developer Guidelines](#ai-agent--developer-guidelines)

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
   │      TrackHubScreen       │                     │       ChartsScreen        │
   │  - Period Toggle / Unlog  │                     │  - Symptom Frequencies    │
   │  - Symptoms Sub-Screen    │                     │  - Cycle Length Trends    │
   │  - Basal Body Temperature │                     │  - Medication Adherence   │
   │  - Intercourse & Contracep│                     └───────────────────────────┘
   └─────────────┬─────────────┘
                 │
                 ▼
   ┌───────────────────────────┐
   │      StorageService       │  ◄─── Local Hive Boxes (No Cloud)
   │  - UserProfile / DayLogs  │
   │  - Medications & Appts    │
   │  - Dynamic Predictions    │
   └───────────────────────────┘
```

Circa uses a clean, unidirectional Flutter architecture:
- **Presentation Layer**: Material 3 Flutter widgets styled with custom warm editorial palette (`CircaColors`).
- **Domain Layer**: Immutable data models with explicit JSON serialization and sentinel-guarded `copyWith` methods.
- **Service Layer**: `StorageService` (`ChangeNotifier`) acting as single source of truth over persistent [Hive](https://pub.dev/packages/hive) boxes.
- **Calculation Layer**: Pure functional math engines (`CycleMath`, `CycleExtractor`, `PregnancyMath`) separated from UI logic.
- **Clock Abstraction**: `AppClock` utility to ensure deterministic, testable cycle calculations.

---

## Supported Personas & Life Stages

Circa dynamically switches its entire user experience, calculations, and UI based on the user's active life stage:

| Persona Mode | Condition | Key Features & Calculations |
| :--- | :--- | :--- |
| **Regular Cycles** | `CycleType.periods` | Menstrual, Follicular, Ovulation, and Luteal phase calculations; dynamic cycle & period length predictions; fertile window estimation; period start/end toggle & unlog. |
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
│   │   ├── cycle_home_screen.dart # Menstrual cycle dial, current phase, next period prediction
│   │   ├── home_tracking_screen.dart # Non-menstruating daily log and wellness dashboard
│   │   ├── postpartum_home_screen.dart # Postpartum recovery and lochia tracker
│   │   ├── pregnancy_home_screen.dart  # Trimester progression, gestational week counter
│   │   └── recovery_home_screen.dart   # Gentle recovery home screen
│   ├── onboarding/                # Multi-branch onboarding questionnaire
│   │   ├── date_entry_screen.dart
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
│       └── track_hub_screen.dart      # Daily logging hub with period start/end toggle/unlog
├── services/
│   └── storage_service.dart       # Hive database persistence, prediction updates, notifications
├── theme/
│   └── colors.dart                # CircaColors design tokens, typography, and theme data
└── utils/
    ├── app_clock.dart             # Mockable system clock for predictable time calculations
    ├── cycle_extractor.dart       # Statistical analysis over historical cycles (averaging, outliers)
    ├── cycle_math.dart            # Mathematical formulas for cycle phases, ovulation, and windows
    ├── pregnancy_math.dart        # Gestational age, trimester, and due date calculation
    └── route_resolver.dart        # Root route dispatcher matching UserProfile to Home screen
```

---

## Data Models & Schema

### `UserProfile` (`lib/models/user_profile.dart`)
Stores overall user configuration and cycle settings:
- `cycleType`: Enum (`CycleType.periods` or `CycleType.noPeriods`).
- `lastPeriod`: DateTime of the latest recorded period start.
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
- `bleedingFlowLevel`: String (`Light`, `Moderate`, `Heavy`, `Unspecified`).
- `bleedingFlowColour`: String (`Bright red`, `Dark red`, `Brown`, `Pink`, etc.).
- `dischargeAmount` & `dischargeColour`: Vaginal discharge characteristics.
- `symptoms`: Map of symptom name to severity (`{'Cramps': 'Moderate', 'Mood': 'Anxious'}`).
- `customSymptoms`: List of user-defined symptoms with custom notes.
- `notes`: Free-text notes (`String`, defaults to empty).
- `intercourseProtected`: Optional boolean (`true` = with protection, `false` = without, `null` = not logged).
- `contraceptionType`: Optional string (`IUD`, `Pill`, `Condom`, `Implant`, etc.).
- `basalBodyTemperature`: Double precision temperature in °F or °C.
- `anomalousCycle` & `anomalousReason`: Allows excluding an irregular cycle (e.g. stress, illness) from predictive averaging.

---

## State Management & Persistence

### Storage Architecture
Circa uses Hive key-value boxes initialized on app startup via `StorageService`:
- `_boxProfile`: Stores the singleton `UserProfile`.
- `_boxLogs`: Stores JSON-serialized `DayLog` objects keyed by `YYYY-MM-DD`.
- `_boxMedications`: Stores `Medication` definitions and dosage logs.
- `_boxAppointments`: Stores scheduled appointments.
- `_boxSettings`: Stores user preferences (reminders, discreet mode, app lock).

### Dynamic Prediction Re-calculation
Whenever a `DayLog` is saved:
1. `StorageService.saveLog(log)` persists the log to Hive.
2. It runs `CycleExtractor.calculatePredictedCycleLength` and `CycleExtractor.calculatePredictedPeriodLength` across all historical logs.
3. If `periodStarted` is modified, it adjusts `profile.lastPeriod` accordingly.
4. It calls `notifyListeners()`, causing `ListenableBuilder` in `main.dart` or individual screens to update reactively.

---

## Core Computational Engines (`lib/utils`)

### 1. `CycleMath` (`lib/utils/cycle_math.dart`)
- Returns `PhaseInfo(name, note)` objects with descriptive labels and messages.
- `daysBetween(a, b)`: Normalized integer difference in calendar days.
- `getDayInCycle(lmp, today, cycleLength)`: 1-indexed day within the current cycle.
- `getNextPeriod(lmp, today, cycleLength)`: Finds the next future period start date.
- `getOvulationDay(cycleLength)`: Estimated at `cycleLength - 14`.
- `getPhase(...)`: Returns cycle phase:
  - **Menstrual**: Day 1 to `periodLength`
  - **Follicular**: Day `periodLength + 1` to `ovulationDay - 3`
  - **Ovulation (Fertile Window)**: Day `ovulationDay - 2` to `ovulationDay + 1`
  - **Luteal**: Post-ovulation until next period.
- `isFertileWindow(date, lmp, cycleLength)`: Returns `true` if date falls within the fertile window (`ovulationDay - 3` to `ovulationDay + 1`).
- `isOvulationDay(date, lmp, cycleLength)`: Returns `true` if the date is the estimated ovulation day.
- `isPredictedPeriod(date, lmp, cycleLength, periodLength)`: Returns `true` if a future date falls within a predicted period window.
- `isRecordedPeriodDay(date, allLogs)`: Checks if a date has explicit flow logged, or falls inside a closed span `[periodStarted -> periodEnded]`.

### 2. `CycleExtractor` (`lib/utils/cycle_extractor.dart`)
- Analyzes chronological `DayLog` sequences to partition distinct menstrual cycles.
- Computes the **median** of historical cycle gaps and period lengths for predictions (falls back to defaults of 28 and 4 if fewer than 3 cycles are logged).

### 3. `PregnancyMath` (`lib/utils/pregnancy_math.dart`)
- `getElapsedDays(lastPeriod, today)`: Days since conception / LMP anchor.
- `getWeeks(elapsedDays)`: Integer weeks from elapsed days (`elapsedDays ~/ 7`).
- `getDays(elapsedDays)`: Remaining days after full weeks (`elapsedDays % 7`).
- `getTrimester(weeks)`:
  - First: Weeks `< 13`
  - Second: Weeks `13–26`
  - Third: Weeks `>= 27`
- `getDueDate(lastPeriod)`: Standard 280-day gestational calculation (`lastPeriod + 280 days`).
- `getDaysToDue(dueDate, today)`: Countdown days remaining until due date.
- `getMonths(weeks)`: Approximate month from week count.
- `getLogoAngle(elapsedDays)`: Progress arc angle (0–359°) for the pregnancy dial UI.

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
  ├── lastPeriod != null                           ──► CycleHomeScreen
  └── lastPeriod == null                           ──► DateEntryScreen (Onboarding)
UserProfile.cycleType == noPeriods                 ──► HomeTrackingScreen
(fallback)                                         ──► IntroScreen
```

### Track Hub Screen (`TrackHubScreen`)
The central daily tracking screen with interactive widgets:
1. **Horizontal Date Strip**: Infinite scrollable date selector centered on the active day.
2. **Period Started / Ended Buttons**:
   - Tap to log menstruation start or end.
   - **Unlog Capability**: Tapping an already logged button immediately unlogs and updates predictions.
   - 30+ day safety prompt when logging long periods.
3. **Symptoms Sub-Screen (`SymptomsSubScreen`)**: Multi-category chips (Cramps, Fatigue, Headaches, Moods, Spotting, Pain) with severity pills and custom notes.
4. **Basal Body Temperature**: Bottom sheet input with precision decimal temperature logging.
5. **Intercourse Tracking**: Protected / Unprotected / None selector.
6. **Contraception Logging**: IUD, Pill, Injection, Implant tracker.

---

## Privacy, Security & Stealth Capabilities

Circa includes privacy protections for sensitive reproductive health data:

1. **Local-Only Storage**: Zero remote servers, zero analytics trackers, zero third-party sync.
2. **Biometric App Lock (`local_auth`)**:
   - Integrates Face ID / Touch ID / Device PIN.
   - Listens to app lifecycle states (`paused`, `inactive`, `resumed`) to re-lock the screen immediately when backgrounded.
3. **Stealth Mode & Alternate Icons (`flutter_dynamic_icon`)**:
   - Enables changing the app icon and name to neutral disguises (e.g. Calculator, Notes, Weather, Clock).
   - Generates and exports decoy shortcut assets to the photo gallery.

---

## Charts & Visual Analytics

The `ChartsScreen` (`lib/screens/charts/`) integrates [`fl_chart`](https://pub.dev/packages/fl_chart) to render trends:
- **Symptoms Tab**: Historical frequency distributions and severity variations over time.
- **Cycles Tab**: Bar charts comparing cycle lengths against the normal 28-day baseline, highlighting anomalous cycles and bleeding day counts.
- **Medications Tab**: Daily adherence percentages and schedule tracking.

---

## Testing & Verification

Circa features automated test coverage spanning unit, widget, and calculation specifications.

### Running Tests
Execute the full test suite from the project root:
```bash
flutter test
```

### Test Suite Structure
- `test/cycle_logic_spec_test.dart`: Complete mathematical specification tests for `CycleMath` and `CycleExtractor`.
- `test/track_hub_period_toggle_test.dart`: Verifies period button toggle, unlogging, UI state updates, and storage persistence.
- `test/track_hub_date_strip_test.dart`: Tests date strip navigation and calendar picker integration.
- `test/track_hub_contraception_test.dart`: Tests contraception logging and nullable field clearing.
- `test/track_symptoms_past_dates_test.dart`: Tests symptom logging across historical dates.
- `test/user_profile_test.dart`: Tests end-to-end onboarding state transitions and database seeding.
- `test/widget_test.dart`: Tests basic widget rendering, page transitions, and animations.
- `integration_test/qa_test.dart`: End-to-end integration test validating midnight rollover, clock rewind, leap year handling, future date blocking, and calendar navigation.

---

## AI Agent & Developer Guidelines

When developing or refactoring features in Circa, adhere to the following patterns:

1. **Preserve Sentinel Pattern in `copyWith`**:
   - When modifying data models (`UserProfile`, `DayLog`), never use plain `field ?? this.field` for nullable properties.
   - Always use `Object? field = _sentinel` to allow callers to explicitly set fields to `null`.

2. **Date Normalization**:
   - Always normalize dates to midnight (`DateTime(d.year, d.month, d.day)`) before using them as keys or comparing timestamps.
   - Use `StorageService.dateKey(date)` (`YYYY-MM-DD`) for storage consistency.

3. **Time Determinism via `AppClock`**:
   - Never call `DateTime.now()` directly in domain logic or screens. Use `AppClock.now()` to ensure all cycle calculations are testable.

4. **Offline-First Integrity**:
   - Do not introduce cloud dependencies or external network requirements. All features must function completely offline.
