# JHENORA (Flutter)

The Flutter version of JHENORA for **Android** and **Windows**. It uses the same Supabase backend as the Java app in `../app`: same tables, Row Level Security policies, storage bucket and Edge Functions. Nothing on the server changes.

## Run it

```sh
cd flutter_app
flutter pub get
flutter run -d windows        # needs Visual Studio with "Desktop development with C++"
flutter run -d <android-id>   # a device or emulator
```

Release builds:

```sh
flutter build apk --release        # or: flutter build appbundle
flutter build windows --release    # output in build/windows/x64/runner/Release
```

### Windows installer

`flutter build windows` produces a portable folder (`jhenora.exe` plus its DLLs and `data/`). To package it as an installer with a setup wizard, Start-menu and desktop shortcuts and an uninstaller, use [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`):

```sh
flutter build windows --release
"%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe" windows\installer\jhenora.iss
```

The output is `build\installer\JHENORA-Setup-<version>.exe`. It installs for the current user without admin rights, or for all users if chosen in the wizard. Keep `AppVersion` in `windows/installer/jhenora.iss` in step with `pubspec.yaml`. The C++ runtime DLLs are bundled, so target PCs don't need the Visual C++ Redistributable.

The installer isn't code-signed, so Windows SmartScreen shows "Windows protected your PC" on first run (**More info → Run anyway**). Signing it needs a code-signing certificate.

Android release signing reads `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Without that file, release builds are signed with the debug key. Keep the keystore and `key.properties` out of git; `.gitignore` already excludes them.

The Android application ID is still `com.campus.campusmate`, so this build installs as an upgrade over the Java app. The version is set in `pubspec.yaml` (`2.0.0+13`). The build number is Android's `versionCode`, which must keep increasing past the Java app's last one (12).

## Configuration

The Supabase URL and anon key are in `lib/core/constants.dart`. Supabase setup (schema, Edge Functions, first admin, "Confirm email" off) is unchanged from the root `README.md`.

## Structure

```
lib/
├── app/            Navigation helpers (role routing, reload-on-return)
├── core/           Constants, theme ("White Paper" tokens), dates, logging
├── models/         Announcement, CampusEvent, AppUser, Department, Organization, FeedFilter
├── network/        Supabase REST/Auth/Functions client, Storage uploads
├── security/       Encrypted session storage, role checks, input validation
├── database/       Offline cache of approved posts
├── repositories/   Data access and business rules (one per table)
├── viewmodels/     MVVM state (ChangeNotifier + provider)
├── services/       Realtime approvals, background sync, network status
├── notifications/  Local notifications (Android channels, Windows toasts)
├── widgets/        Shared UI (cards, chips, badges, adaptive navigation)
├── screens/        Screens, plus screens/admin/ for the dashboard modules
└── utils/          Feed filtering, image processing
```

Architecture is the same as the Java app: MVVM + repositories with manual dependency injection (`repositories/repository_provider.dart`), with no DI framework.

## Platform differences

| Feature | Android | Windows |
|---|---|---|
| Navigation | Floating bottom bar | Bottom bar on narrow windows, side rail from 900px wide |
| Background sync (new posts, approvals) | WorkManager every 15 min, even when the app is closed | Every 15 min while the app is open |
| Instant approval notifications (Realtime) | While the app is running | While the app is running |
| Profile photo | Gallery or camera | File picker |
| Live Display | Immersive full screen, screen kept on | Full-screen window, screen kept on |
| Secure storage | Android Keystore | Windows DPAPI |

## Changes from the Java app

Behaviour matches the Java app screen for screen, with these deliberate differences:

- **Offline cache** is a JSON file per post type in the app support folder, not Room. That works the same on both platforms with no native database. It is cleared on logout.
- **Realtime** runs in the app process instead of an Android foreground service, so there is no permanent "Listening for approval updates" notification. With the app closed, the 15-minute background sync still reports approvals.
- **Logout** also revokes the session on the server (`auth/v1/logout`). Login is now audit-logged.
- **Notification settings** has a screen (Profile → Notification Settings). The Java app stored these toggles but had no screen for them.
- **Live Display** has a visible Log out button for display accounts and a Back button (or Esc) when an admin previews it. Long-press or right-click the logo to exit full screen.
- **Live Display expiry** (`lib/utils/live_display_rules.dart`): every post leaves the rotation when it's over.
  - An event goes at its end date and time, or at the end of its start day when it has no end date. Before, an event with no end date stayed on screen forever.
  - An announcement goes at the end of its date's day, or 7 days after posting when it has no date. Before, a dated announcement disappeared at its start time.
  - Expiry is checked before every slide.
- **Calendar** shows every approved announcement, not just the Bulletin feed's current page.
- **Fixes:**
  - Removing an organization leader now clears `leader_id` with `null`. The Java app sent `""`, which Postgres rejects for a uuid column.
  - Demoting a leader clears `department` with `null` instead of `""`, which broke the foreign key to `departments(name)`.
  - Editing someone else's General post keeps its original department.
  - Faculty and organization leaders can only scope posts to their own department, matching `RoleManager.canPostToDepartment`.

## Tests

```sh
flutter analyze
flutter test
```

The unit tests cover feed filtering (ported from the Java `PostFiltersFeedTest`), PostgREST query building and encoding, JSON mapping, date formatting, input validation, logo/photo processing and the offline cache.

## Windows icon

`windows/runner/resources/app_icon.ico` is generated from the logo. To regenerate it: `dart run tool/generate_windows_icon.dart`.
