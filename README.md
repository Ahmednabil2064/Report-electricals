# REPORT — Electrical Maintenance Reporting System

Flutter-based maintenance reporting application for electrical maintenance teams in cement plants.

## Application identity
- App display name: **REPORT**
- Developer: **Eng.AhmedNabil**
- Offline-first local SQLite database.
- Arabic and English interface/report support (Cairo fonts).

## Included features
- Daily maintenance log with multiple reports per date.
- Export all saved reports for the selected date into one PDF.
- Equipment history and employee evaluation.
- Master data for equipment and employees, including add/edit/import/export workflows.
- Employee selection by Code No., SAP No., or searchable employee name.
- Work category includes **Shift Work Coverage / تغطية العمل في الورديات**.
- Per-technician 0–100% performance slider while entering a report. This score is stored with the technician/report data and is not printed in the maintenance PDF.
- Employee evaluation dashboard includes average work-performance score calculated from saved report entries.
- Attendance register supports Present, Absent, Sick Leave, Annual Leave, and Shift Change records by date.
- Attendance KPIs show present/absence/sick-leave/shift-change counts and recorded-day attendance rate for the selected reporting period.
- Shift-change records include From Shift and To Shift fields.
- Attendance data is included in JSON backup and restore.
- Report-themed application icon and logo.

## Known limitation
- Work categories are currently the built-in categories (including Shift Work Coverage). Add/edit/delete of custom work categories from Master Data remains a future enhancement; the current report data model uses the fixed WorkType enum.

## Project notes
The Flutter package identifier remains `cement_maintenance_app` to preserve existing imports and Android application identity. The visible application name is REPORT.

## Build APK
Install Flutter (stable) and Android SDK, then run:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

APK output: `build/app/outputs/flutter-apk/app-release.apk`

## GitHub
Upload the complete project folder contents to a GitHub repository. Keep the `.github/workflows` folder to retain the configured Android build workflow.


## REPORT – additional performance and master-data features

- Database schema version 4 adds a persistent `work_categories` master table. Existing built-in categories are seeded automatically; user-defined categories can be created, edited, searched, activated, or deactivated from Master Data. Deactivation is soft (historical records are preserved).
- Category master data is included in JSON backup and restore.
- Technician Evaluation includes a KPI dashboard for attendance rate (Present / (Present + Absent)), average technician job score, preventive-maintenance/cleaning work share, inspection work share, jobs participated, and recorded shift changes.
- KPI values are derived from the selected employee and selected reporting period. Work-share values are activity mix indicators, not proof of PM schedule compliance.
- Safety, LOTO, near-miss, first-time-fix, rework, emergency-work, MTTR, and RCA KPIs are listed as future data-capture requirements; they are not fabricated from unavailable records.

**Important limitation:** Custom work categories are currently managed in Master Data but the report-entry selector remains based on the built-in `WorkType` enum. A follow-on model/UI migration is required before user-created categories can be selected on new maintenance reports.

## Validation

Run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build apk --release` on a machine with Flutter SDK installed before operational deployment.
