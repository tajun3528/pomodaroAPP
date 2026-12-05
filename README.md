# Study Pomodoro

An Android app that keeps your study time on the Pomodoro rhythm and keeps
distracting notifications away while you focus.

- **Timer:** 25 min focus → 5 min break, and a 15 min long break after every 4
  focus sessions. Every length can be changed in Settings.
- **Alarms that ring on time:** Android itself schedules the end-of-session alarm,
  so it rings even if the screen is locked or the app is closed.
- **Live countdown:** a notification shows the time left, with Pause / Skip /
  Start buttons. On Android 16 it can also show as a chip in the status bar.
- **Subjects and tasks:** say what you are studying. Each finished pomodoro is
  counted for that subject and task.
- **Stats:** today, your streak, a 7-day chart, time per subject, full history,
  and CSV export.
- **Daily goal and streak:** for example 8 pomodoros a day.
- **Background noise:** white, pink or brown noise during focus.
- **Notification control:**
  - **Blocked apps:** pick apps (for example Instagram or TikTok). While blocking
    is on, their notifications are hidden and saved in the **Held** list.
  - **When blocking is on:** automatically during focus (you can switch this off
    in Settings), and whenever you turn on the **Study mode** switch.
  - **Inbox:** see the notifications on your phone inside the app. Open, dismiss
    or clear them by hand.
  - **When blocking ends:** you get one summary notification. While Study mode is
    on, a small notification with a **Turn off** button shows that blocking is
    active.

All data stays on the phone. The app has no internet permission.

## Run it on the emulator

```powershell
flutter emulators --launch Pixel_6
flutter run
```

## Install it on your phone

1. On the phone, turn on **Developer options**: go to Settings → About phone and
   tap **Build number** 7 times.
2. In Settings → System → Developer options, turn on **USB debugging**.
3. Connect the phone with a USB cable and allow the computer on the phone.
4. Run:

   ```powershell
   flutter build apk --release
   flutter install --release
   ```

You can also copy `build\app\outputs\flutter-apk\app-release.apk` to the phone
and open it. In that case, before giving Notification access, open **App info**
for Study Pomodoro, tap **⋮**, and choose **Allow restricted settings** (Android
13 and newer).

## First start: the permissions

| Permission | Why | Where |
|---|---|---|
| Notifications | the end-of-session alarm and the live countdown | asked the first time you tap **Start** |
| Notification access | blocking apps and the Inbox | **Inbox** tab → **Open settings** → switch on *Study Pomodoro* |
| Exact alarms | alarms ring on the second | granted automatically on Android 13+ |

If alarms come late or blocking stops on your phone (some Xiaomi, Huawei or
Samsung phones do this), open **App info** and set battery use to
**Unrestricted**. Don't use **Force stop**: Android then cancels the app's
scheduled alarms until you open it again.

## Good to know

- A blocked app may still make a very short sound or vibration before it is
  hidden. Android plays the sound first and only then tells blocking apps about
  the notification.
- Phone calls still ring. Calls are not app notifications.
- **Open** on a held notification goes to the exact chat or post while the app
  keeps running. After a phone restart it opens that app's main screen instead.
- On Android 15 and newer, Android may hide sensitive text (like one-time codes)
  from blocking apps.
- Background noise plays while the app is open. Turn on **Keep screen on
  during focus** to keep it going.
- Debug builds have **Settings → Developer → Test mode**, where every minute
  lasts one second. It's handy for trying the whole cycle quickly.

## For developers

```
lib/
  core/        pure logic: pomodoro_engine, stats_calculator, csv_exporter
  models/      settings, timer state, study data, phone notifications
  data/        JSON files in the app's private folder (atomic writes)
  services/    timer notifications, notification-control bridge, noise, wakelock
  state/       ChangeNotifier controllers (timer, inbox, study, history, settings)
  ui/          screens and widgets
android/app/src/main/kotlin/com/studyfocus/study_pomodoro/
  StudyNotificationListener.kt   holds notifications from blocked apps
  BlockingRules.kt               pure blocking rules (unit-tested)
  ControlLogic.kt                switching blocking on/off, alarms, native notifications
  ControlChannel.kt              bridge to Dart
  HeldStore.kt, ControlStore.kt  saved Held list and settings
tool/generate_sounds.dart        creates the alarm chimes and noise loops
```

- **The timer never counts down a number.** It stores when the phase ends and
  shows `end - now`, so it stays right across a locked screen, the app being
  killed, or the phone sleeping.
- **Catching up:** when the app opens, it records any sessions that finished
  while it was closed.

Checks:

```powershell
flutter analyze
flutter test
cd android; .\gradlew.bat :app:testDebugUnitTest
```

Make the sounds again (after changing `tool/generate_sounds.dart`):

```powershell
dart run tool/generate_sounds.dart
```

Useful `adb` commands for testing (adb is in
`%LOCALAPPDATA%\Android\Sdk\platform-tools`):

```powershell
# Give notification access without tapping through Settings
adb shell cmd notification allow_listener com.studyfocus.study_pomodoro/com.studyfocus.study_pomodoro.StudyNotificationListener
# Post a test notification (from the "Shell" app)
adb shell cmd notification post -t "Hello" test1 "A distracting message"
# Make the emulator receive an SMS (from the Messages app)
adb emu sms send 5551234 "Are you studying?"
# Pretend the phone is in deep sleep (Doze), then go back to normal
adb shell dumpsys deviceidle force-idle
adb shell dumpsys deviceidle unforce
```
