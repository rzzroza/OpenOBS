# Stage 1 Performance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove per-second whole-screen rebuilds and other UI hot spots without changing behavior.

**Architecture:** Keep the single `_StudioScreenState` but drive rapidly changing values (durations, stats, bitrate) through `ValueNotifier`s consumed by small `ValueListenableBuilder`/`AnimatedBuilder` subtrees. Isolate the camera preview with `RepaintBoundary` and stop building collapsed settings.

**Tech Stack:** Flutter/Dart, widget tests, GitHub Actions CI (no local Flutter SDK).

**Spec:** `docs/2026-12-20-performance-design.md`

## Global Constraints
- No behavior or feature changes: same labels, same callbacks, same persisted keys.
- `lib/main.dart` stays the single app file (no big restructure in stage 1).
- No Flutter/Android SDK locally: tests and APK verified in CI.
- Every task ends with a commit.

## Review Focus
- Live durations keep updating every second (badge, stats card) after removing `setState`.
- Reset paths (`_startTicker`, `_stop`) still zero the durations.
- Settings still work after switching `maintainState` to false (text fields keep their controllers).
- Bitrate/FPS/dropped stats still update while streaming.
- Preview keeps rendering; nothing repaints it on unrelated state changes.

---

### Task 1: Ticker without whole-screen setState

**Files:**
- Modify: `lib/main.dart`
- Test: `test/widget_test.dart`

**Interfaces:**
- Produces: `final ValueNotifier<int> _tick` on `_StudioScreenState`; `_startTicker()` increments it.

- [ ] **Step 1: Write the failing test**

In `test/widget_test.dart`, after the existing live/stat test setup pattern:

```dart
testWidgets('durasi live bertambah tiap detik', (tester) async {
  tester.view.physicalSize = const Size(400, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
  const channel = MethodChannel('com.openobs.stream/control');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'listVideoFilters') return <String>[];
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

  await tester.pumpWidget(const OpenObsApp());
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mulai Rekam'));
  await tester.pumpAndSettle();

  expect(find.text('00:00'), findsWidgets);
  await tester.pump(const Duration(seconds: 1));
  expect(find.text('00:01'), findsWidgets);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/widget_test.dart --plain-name 'durasi live bertambah tiap detik'`
Expected: FAIL locally unavailable (no SDK) → CI. Failure reason before the fix: no `00:01` because the ticker never fires during `pump(Duration(seconds:1))`? (Timer.periodic does fire in fake async; if it passes before the change, keep it as a regression test and continue.)

- [ ] **Step 3: Implement**

In `_StudioScreenState` near the other fields:

```dart
final ValueNotifier<int> _tick = ValueNotifier<int>(0);
```

`_startTicker()`:

```dart
_ticker = Timer.periodic(const Duration(seconds: 1), (_) {
  if (!mounted) return;
  _liveFor += const Duration(seconds: 1);
  if (_record && !_paused) _recordFor += const Duration(seconds: 1);
  if (_record && _recordPath.isNotEmpty) {
    try {
      final file = File(_recordPath);
      if (file.existsSync()) _recordingBytes = file.lengthSync();
    } catch (_) {
      // File can rotate or vanish mid-session; keep the last known size.
    }
  }
  _tick.value++;
});
```

Reset helper (used by `_startTicker` start and `_stop`): set the three fields to zero and `_tick.value++`.

Wrap the live badge text (`_LiveBadge(text: _fmt(_liveFor), ...)`) and the stats card in:

```dart
ValueListenableBuilder<int>(
  valueListenable: _tick,
  builder: (context, _, __) => /* existing widget */,
)
```

Dispose: add `_tick.dispose();` in `dispose()`.

- [ ] **Step 4: Run tests**

Run: `flutter test` → CI. Expected: PASS, including the new test.

- [ ] **Step 5: Commit**

```bash
git add lib/main.dart test/widget_test.dart
git commit -m "perf: tick live durations without rebuilding the whole screen"
```

---

### Task 2: Stats and bitrate updates without whole-screen setState

**Files:**
- Modify: `lib/main.dart`

**Interfaces:**
- Consumes: `_tick` from Task 1.
- Produces: `final ValueNotifier<int> _statsTick`; status listener no longer calls `setState` for `stats:`/`bitrate:`.

- [ ] **Step 1: Implement**

Add `final ValueNotifier<int> _statsTick = ValueNotifier<int>(0);` and dispose it.

In the status listener:

```dart
if (status.startsWith('stats:')) {
  // update _fps/_dropped
  _statsTick.value++;
  return;
}
if (status.startsWith('bitrate:')) {
  // update _actualBitrateKbps/_stats
  _statsTick.value++;
  return;
}
```

before the shared `setState`. Keep `record:` and connection statuses inside `setState`.

Listen in the stats card:

```dart
AnimatedBuilder(
  animation: Listenable.merge([_tick, _statsTick]),
  builder: (context, _) => /* existing stats Column */,
)
```

and in `_statusBar` wrap the `_stats` Text with `ValueListenableBuilder<int>(valueListenable: _statsTick, ...)`.

- [ ] **Step 2: Verify**

Run: `flutter test` → CI. Expected: PASS (existing stats tests still find the values).

- [ ] **Step 3: Commit**

```bash
git add lib/main.dart
git commit -m "perf: drive stats and bitrate text from notifiers"
```

---

### Task 3: RepaintBoundary around the camera preview

**Files:**
- Modify: `lib/main.dart`

- [ ] **Step 1: Implement**

Where the preview is built:

```dart
? const RepaintBoundary(child: AndroidView(viewType: OpenObsStream.previewViewType))
```

Keep the screen-capture placeholder branch unchanged.

- [ ] **Step 2: Verify**

Run: `flutter test` → CI. Expected: PASS (no behavior change; visual check on device).

- [ ] **Step 3: Commit**

```bash
git add lib/main.dart
git commit -m "perf: isolate camera preview with RepaintBoundary"
```

---

### Task 4: Build settings only when expanded

**Files:**
- Modify: `lib/main.dart`
- Test: `test/widget_test.dart`

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('settings tidak dibangun saat tertutup', (tester) async {
  tester.view.physicalSize = const Size(400, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(const OpenObsApp());
  await tester.pumpAndSettle();
  expect(find.text('FILTER VIDEO'), findsNothing);
  await tester.tap(find.text('Pengaturan'));
  await tester.pumpAndSettle();
  expect(find.text('FILTER VIDEO'), findsOneWidget);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/widget_test.dart --plain-name 'settings tidak dibangun saat tertutup'` → CI. Expected before fix: FAIL (`FILTER VIDEO` already built while collapsed).

- [ ] **Step 3: Implement**

In `_advancedSettings`, change `maintainState: true` to `false` (keep the `ValueKey`).

- [ ] **Step 4: Run tests**

Run: `flutter test` → CI. Expected: PASS. Existing tests that open `Pengaturan` first keep working.

- [ ] **Step 5: Commit**

```bash
git add lib/main.dart test/widget_test.dart
git commit -m "perf: build settings children only while expanded"
```

---

### Task 5: Final verification

- [ ] **Step 1:** Push and wait for the CI run to be green.
- [ ] **Step 2:** Confirm the release APK is published to `latest-apk`.
- [ ] **Step 3:** Install and check on device: live duration, stats, camera preview, settings.
