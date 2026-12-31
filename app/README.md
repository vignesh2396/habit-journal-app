# Habit & Journal App (Flutter / Drift / PocketBase)

A brand-new, clean-room, local-first cross-platform personal habit tracker and daily Markdown journal built with **Flutter (Dart)**, targeting **Desktop Web** and **Android (sideloaded APK)**.

## Features Implemented (v1)

- **Today (`/today`)** — Minimalist 5-day Habit × Day check-off cards with single-tap Done/Missed toggle, long-press/right-click Skip/Rest & cell notes, active streak badge, habit detail navigation, and jump-to-today journal entry.
- **Habit Detail (`/habit/:id` & `/demo/habits/:id`)** — Clean vertical card stack: interactive Month Calendar, **Last 3 Months** day-numbered heatmap, **Last Year** `fl_chart` line chart, **Notes** timeline, and overflow actions (`...`) to edit/archive/delete.
- **Matrix (`/matrix`)** — Excel-style scrollable Habit × Day grid with frozen habit name column, keyboard navigation (`Arrows`, `Space`, `Enter`) on web, plus a **Year Heatmap** view.
- **Journal (`/journal` & `/journal/:date`)** — Single entry per calendar date combining user-editable prompt templates (create, edit, reorder, archive, label snapshots preserved inside `prompt_answers_json`), freeform Markdown body with Write / Preview / Split toggle (`flutter_markdown_plus`), date picker, "On This Day" lookback, tags, and full-text search.
- **Insights (`/insights`)** — KPI summary cards, weekly/monthly completion-rate line chart, day-of-week bar chart (`fl_chart`), and Excel-style sortable habit summary table.
- **Settings & Data (`/settings`)** —
  - Multi-tab Excel (`.xlsx`) history importer wizard with sheet role mapping, editable cell token parser, dry-run preview, and idempotent upsert commit.
  - Ongoing export to `.xlsx` (yearly Matrix + Summary + Journal tabs), `.csv` (`habit_logs.csv` & `journal_entries.csv`), and full lossless `.json` backup/restore.
  - Self-hosted **PocketBase** sync engine (`SyncRepository`) with outbox dirty flags, soft deletes (`deleted_at`), unique-collision Last-Write-Wins merge (`client_updated_at`), and incremental pull (`updated > cursor`).
  - Android daily reminders (`flutter_local_notifications` + `timezone`), home-screen widget provider (`home_widget` Kotlin `HabitWidgetProvider`), and optional biometric/PIN app lock (`local_auth` + `flutter_secure_storage`) cleanly guarded behind platform checks so Web builds cleanly.

## Building & Serving (Web)

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter build web --release --output=dist
```

Serve the built static folder (`dist/`) with any static web server:

```bash
npx serve dist
```

*(Opening `dist/index.html` straight from disk will not work because browsers restrict WebAssembly/module loading on `file://` URLs.)*

### Drift WASM Web Assets (OPFS / IndexedDB)

To enable full SQLite WASM on Web, download the matching `sqlite3.wasm` and build/copy `drift_worker.js` into `web/` (see Drift Web docs). Configure your static host with COOP/COEP headers (example in `pocketbase/nginx.conf.example`) for OPFS; otherwise Drift falls back automatically to IndexedDB.

## Building the Android Sideload APK

1. Copy `android/key.properties.example` to `android/key.properties` and point it to your release keystore (optional; when absent, release builds fall back to debug signing for local sideload testing).
2. Build the split release APK:

```bash
flutter build apk --release --split-per-abi
```

Install the generated `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` on your Android device.

## In-App Android Updates (GitHub Releases)

The Android app includes a GitHub Releases updater under **Settings -> App Updates (Android)** (plus `.github/workflows/android-release.yml` at repo root):

1. Create one persistent keystore using the `keytool` command in `android/key.properties.example` and keep a backup of it.
   - Switching from a debug-signed APK to your release keystore forces an uninstall once (different signature), so export a **JSON Backup** in Settings first.
2. Push this project to a **public** GitHub repository.
3. Add these 4 repository secrets under **Settings -> Secrets and variables -> Actions**:
   - `ANDROID_KEYSTORE_BASE64` — base64-encoded `.jks` file (`[Convert]::ToBase64String([IO.File]::ReadAllBytes("path\to\upload-keystore.jks"))`)
   - `ANDROID_KEY_ALIAS`
   - `ANDROID_KEY_PASSWORD`
   - `ANDROID_STORE_PASSWORD`
4. Two ways to ship updates:
   - **Auto-release on push to `main`:** Push any code change under `app/**` (Markdown-only edits are ignored). GitHub Actions automatically bumps the patch version + build number from the latest `v*` tag, builds the signed split-ABI APKs + `.sha256` checksums, and publishes a new GitHub Release without committing back to `main`.
   - **One-command manual release:** From repo root run:
     ```powershell
     .\release.ps1 "Describe change"
     ```
     (Supports `-Bump minor`, `-Bump major`, and `-DryRun`.) It syncs against remote tags, bumps `app/pubspec.yaml`, commits, tags `vX.Y.Z`, and pushes `main --tags`.
5. GitHub Actions builds the signed split-ABI APKs + `.sha256` checksums and publishes a GitHub Release.
6. In the Android app under **Settings -> App Updates (Android)**, enter `owner/repo` and tap **Save Repo**. The app checks for newer releases, verifies SHA-256 before launching Android's installer, and keeps all local SQLite data across updates signed with the same keystore.

## Self-Hosted PocketBase Setup

See `pocketbase/docker-compose.yml` to launch PocketBase locally or behind Tailscale/HTTPS:

```bash
cd pocketbase
docker compose up -d
```

The mounted migration `pocketbase/pb_migrations/1700000000_init_collections.js` automatically creates the 4 collections (`habits`, `habit_logs`, `prompt_templates`, `journal_entries`) with unique indexes and per-user API access rules on first boot. Disable public self-registration in the PocketBase Admin UI after creating your account.
