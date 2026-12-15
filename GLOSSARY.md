# Circa Domain Glossary & Concepts

This document defines the core domain concepts, terminology, and tracking modes used across the **Circa** app.

---

## 1. Life Stages & Tracking Modes

- **Periods Mode (`CycleType.periods`)**: The standard menstrual cycle tracking mode with cycle phases, period predictions, and optional fertility tracking.
- **No-Periods Mode (`CycleType.noPeriods`)**: Designed for users who do not menstruate (e.g., hormonal contraception, PCOS, menopause, or hormone therapy). Tracks wellness, symptoms, hormones, and custom recurring markers without menstrual predictions.
- **Pregnancy Mode (`isPregnant`)**: Tracks an active pregnancy with gestational age, trimesters, estimated due date countdown, symptoms, and prenatal appointments.
- **Postpartum Mode (`PregnancyOutcome.postpartum`)**: Post-birth ("fourth trimester") recovery tracking, focused on gentle check-ins, lochia bleeding, mood, pain, sleep, energy, and feeding.
- **Recovery Mode (`PregnancyOutcome.recovery`)**: A gentle physical and emotional recovery mode following pregnancy loss, without baby or fertility prompts.

---

## 2. Menstrual Cycle & Fertility Concepts

- **Period**: A logged episode of menstrual bleeding, marked by `periodStarted` / `periodEnded` dates and/or bleeding flow logs (`Light`, `Medium`, `Heavy`). Separate bleeding logs ≥ 15 days apart start a new period.
- **Period Length (`periodLengthInDays`)**: The number of days a period lasts (defaults to 4 days, then dynamically estimated from historical cycles).
- **Cycle**: The full span from the first day of one period (Cycle Day 1) to the day before the next period starts.
- **Cycle Day**: The 1-indexed day count within the current cycle starting from the active period start date.
- **Cycle Length (`cycleLengthInDays`)**: Total days between consecutive period starts (defaults to 28 days; switches to the median of historical cycles once 3+ cycles are logged).
- **Last Period / LMP (`lastPeriod`)**: The anchor date of the most recent recorded period start, used to calculate cycle day, predictions, or gestational age.
- **Predicted Period**: Future dates projected to be menstrual days based on `lastPeriod`, `cycleLengthInDays`, and `periodLengthInDays`.
- **Anomalous Cycle**: A cycle flagged as irregular (with an optional `anomalousReason`) so it can be highlighted in charts and accounted for separately.
- **Cycle Phases**:
  - **Menstrual**: Active recorded period days.
  - **Follicular**: Post-period days leading up to the fertile window.
  - **Ovulation**: The fertile window surrounding the estimated ovulation day.
  - **Luteal**: Post-ovulation days leading up to the next period.
- **Ovulation Day**: Estimated as `cycleLengthInDays - 14`.
- **Fertile Window**: The 5-day span around ovulation (`ovulationDay - 3` through `ovulationDay + 1`). Visibility is optional via the **Show Fertility** (`showFertility`) setting.

---

## 3. Pregnancy & Postpartum Concepts

- **Gestational Age**: Elapsed time since `lastPeriod` (LMP), displayed in **weeks + days** (and approximate months).
- **Trimester**: Pregnancy stage based on gestational weeks — **First** (weeks 1–12), **Second** (weeks 13–26), and **Third** (weeks 27+). Postpartum is referred to as the **Fourth Trimester**.
- **Estimated Due Date (EDD)**: Projected delivery date calculated as `lastPeriod + 280 days`, along with a countdown of days remaining.
- **Lochia**: Postpartum vaginal bleeding tracked in Postpartum Mode via the bleeding flow logger.

---

## 4. No-Periods Mode Concepts

- **Anchor**: A recurring personal marker used in place of a period start date for No-Periods users (e.g., *Shot day* every 7 days, *New pill pack* every 28 days, *New patch or ring* every 28 days, or *A day of my own*).
- **Hormones**: Optional list of contraception or hormone therapies the user is taking, captured during No-Periods onboarding to contextualize symptom patterns.

---

## 5. Daily Tracking & Health Records

- **Day Log (`DayLog`)**: A single calendar day's health record (keyed by `YYYY-MM-DD`) holding all observations for that date.
- **Bleeding Flow & Colour**: Daily bleeding intensity (`Light`, `Medium`, `Moderate`, `Heavy`) and colour (`Bright red`, `Dark red`, `Brown`, `Pink`, etc.).
- **Discharge**: Daily vaginal discharge amount and colour.
- **Symptoms & Custom Symptoms**: Standard symptoms with severity/state levels (e.g., *Cramps*, *Fatigue*, *Headaches*, *Bloating*, *Mood changes*, *Sleep*, *Libido*, *Appetite*, *Spotting*, *Pain*, *Energy*, *Feeding*) plus user-defined `CustomSymptom` entries with details.
- **Basal Body Temperature (BBT)**: Daily resting body temperature measurement logged on a `DayLog`.
- **Intercourse & Contraception**: Logs whether intercourse was protected or unprotected (`intercourseProtected`) and the method used (`contraceptionType`, e.g., IUD, Pill, Condom, Implant).
- **Notes**: Free-text daily journal notes attached to a `DayLog`.
- **Medication**: A tracked prescription or supplement with a schedule (`everyday`, `every_week`, `specific_days`, `as_needed`), times, and optional reminders.
- **Appointment**: A scheduled healthcare visit with a name, date, optional time, and reminder toggle.

---

## 6. App & Privacy Concepts

- **User Profile (`UserProfile`)**: The singleton record storing the user's active life stage, cycle parameters, fertility preference, hormones, anchor, and tracking preferences.
- **Elastic Range Picker**: The multi-period calendar interaction model that lets users tap to create, expand, contract, or shift period date ranges—starting a new period automatically if a tapped date is > 10 days away from the active range.
- **Charts & Time Scales**: Visual analytics split into **Symptoms**, **Cycles**, and **Medications** tabs, viewable across **Cycle**, **Monthly**, or **Yearly** time scales (`TimeScale`).
- **App Lock**: Biometric or device-PIN lock (`local_auth`) that automatically re-locks the app whenever it is backgrounded.
- **Stealth / Discreet Mode**: Privacy feature that disguises the app's launcher icon as a neutral utility (*Calculator*, *Notes*, *Weather*, or *Clock*).
