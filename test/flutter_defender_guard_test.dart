import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_defender/flutter_defender.dart';
import 'package:flutter_defender/flutter_defender_platform_interface.dart';
import 'package:flutter_defender/src/platform/pigeon/defender_messages.g.dart'
as pigeon;
import 'package:flutter_defender/src/platform/pigeon_flutter_defender_platform.dart';
import 'package:flutter_defender/src/ui/capture_backdrop.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class FakeFlutterDefenderPlatform
    with MockPlatformInterfaceMixin
    implements FlutterDefenderPlatform {
  final List<(bool secureActive, bool overlayHardeningActive)> protectionCalls =
  <(bool, bool)>[];
  final List<pigeon.LifecycleSnapshot> savedSnapshots =
  <pigeon.LifecycleSnapshot>[];

  FlutterDefenderPlatformCallbacks? callbacks;
  pigeon.NativeRuntimeState runtimeState = pigeon.NativeRuntimeState(
    isForeground: true,
    isScreenCaptured: false,
    isEmulator: false,
    supportsOverlayHardening: true,
  );
  pigeon.LifecycleSnapshot lifecycleSnapshot = pigeon.LifecycleSnapshot(
    lastBackgroundedAtMs: null,
    wasAuthenticated: false,
    activeGuardKind: pigeon.DefenderGuardKind.none,
  );
  pigeon.AdvancedSecuritySignals advancedSecuritySignals =
  pigeon.AdvancedSecuritySignals(
    rootedOrJailbroken: false,
    proxyEnabled: false,
    vpnEnabled: false,
    debuggerAttached: false,
    tamperingDetected: false,
    tamperingDetails: null,
  );
  final Map<String, String> secureStorage = <String, String>{};
  bool throwOnGetRuntimeState = false;
  bool throwOnSetProtectionState = false;
  bool throwOnSecureWrite = false;
  bool throwOnSecureRead = false;
  bool throwOnSecureDelete = false;
  bool throwOnSecureClearAll = false;
  Completer<pigeon.NativeRuntimeState>? getRuntimeStateCompleter;
  Duration loadLifecycleSnapshotDelay = Duration.zero;
  int secureClearAllCallCount = 0;

  /// Protection state as last applied on the native side.
  bool nativeSecureActive = false;

  /// When set, the next [setProtectionState] call is held until it completes.
  /// Later calls queue behind it, matching platform-channel FIFO delivery.
  Completer<void>? setProtectionStateGate;
  Future<void>? _pendingProtection;

  @override
  Future<void> clearLifecycleSnapshot() async {
    lifecycleSnapshot = pigeon.LifecycleSnapshot(
      lastBackgroundedAtMs: null,
      wasAuthenticated: false,
      activeGuardKind: pigeon.DefenderGuardKind.none,
    );
  }

  final List<(int? byteCount, int width, int height)> backdropCalls =
      <(int?, int, int)>[];

  @override
  Future<void> setCaptureBackdrop({
    required Uint8List? rgba,
    required int width,
    required int height,
  }) async {
    backdropCalls.add((rgba?.length, width, height));
  }

  @override
  Future<pigeon.NativeRuntimeState> getRuntimeState() async {
    if (throwOnGetRuntimeState) {
      throw PlatformException(code: 'runtime_state_failure');
    }
    final Completer<pigeon.NativeRuntimeState>? completer =
        getRuntimeStateCompleter;
    if (completer != null) {
      return completer.future;
    }
    return runtimeState;
  }

  @override
  Future<pigeon.AdvancedSecuritySignals> getAdvancedSecuritySignals() async =>
      advancedSecuritySignals;

  @override
  Future<void> preparePlayIntegrity(int cloudProjectNumber) async {}

  @override
  Future<String> requestPlayIntegrityToken(String requestHash) async =>
      'integrity-token';

  @override
  Future<bool> isAppAttestSupported() async => false;

  @override
  Future<String> generateAppAttestKey() async => 'app-attest-key';

  @override
  Future<Uint8List> attestAppAttestKey({
    required String keyId,
    required Uint8List clientDataHash,
  }) async => Uint8List(0);

  @override
  Future<Uint8List> generateAppAttestAssertion({
    required String keyId,
    required Uint8List clientDataHash,
  }) async => Uint8List(0);

  @override
  Future<pigeon.LifecycleSnapshot> loadLifecycleSnapshot() async {
    if (loadLifecycleSnapshotDelay == Duration.zero) {
      return lifecycleSnapshot;
    }
    return Future<pigeon.LifecycleSnapshot>.delayed(
      loadLifecycleSnapshotDelay,
          () => lifecycleSnapshot,
    );
  }

  @override
  Future<void> saveLifecycleSnapshot(pigeon.LifecycleSnapshot snapshot) async {
    lifecycleSnapshot = snapshot;
    savedSnapshots.add(snapshot);
  }

  @override
  void setCallbacks(FlutterDefenderPlatformCallbacks? callbacks) {
    this.callbacks = callbacks;
  }

  @override
  Future<void> setProtectionState({
    required bool secureActive,
    required bool overlayHardeningActive,
  }) async {
    if (throwOnSetProtectionState) {
      throw PlatformException(code: 'protection_state_failure');
    }
    protectionCalls.add((secureActive, overlayHardeningActive));
    final Completer<void>? gate = setProtectionStateGate;
    setProtectionStateGate = null;
    final Future<void>? pending = _pendingProtection;
    if (gate == null && pending == null) {
      nativeSecureActive = secureActive;
      return;
    }
    final Future<void> applied = (pending ?? Future<void>.value()).then((
        _,
        ) async {
      if (gate != null) {
        await gate.future;
      }
      nativeSecureActive = secureActive;
    });
    _pendingProtection = applied;
    await applied;
    if (identical(_pendingProtection, applied)) {
      _pendingProtection = null;
    }
  }

  @override
  Future<void> secureWrite({required String key, required String value}) async {
    if (throwOnSecureWrite) {
      throw PlatformException(code: 'secure_write_failure');
    }
    secureStorage[key] = value;
  }

  @override
  Future<String?> secureRead(String key) async {
    if (throwOnSecureRead) {
      throw PlatformException(code: 'secure_read_failure');
    }
    return secureStorage[key];
  }

  @override
  Future<void> secureDelete(String key) async {
    if (throwOnSecureDelete) {
      throw PlatformException(code: 'secure_delete_failure');
    }
    secureStorage.remove(key);
  }

  @override
  Future<void> secureClearAll() async {
    secureClearAllCallCount += 1;
    if (throwOnSecureClearAll) {
      throw PlatformException(code: 'secure_clear_failure');
    }
    secureStorage.clear();
  }

  void emitScreenshot() {
    callbacks?.onScreenshotDetected?.call();
  }

  void emitScreenCaptureChanged(bool active) {
    callbacks?.onScreenCaptureChanged?.call(active);
  }

  void emitOverlayViolation() {
    callbacks?.onOverlayViolation?.call();
  }

  void emitOverlayCleared() {
    callbacks?.onOverlayCleared?.call();
  }

  void emitForegroundStateChanged(bool active) {
    callbacks?.onForegroundStateChanged?.call(active);
  }

  void emitWindowFocusChanged(bool hasFocus) {
    callbacks?.onWindowFocusChanged?.call(hasFocus);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFlutterDefenderPlatform fakePlatform;
  late FlutterDefender defender;
  late DateTime now;

  setUp(() async {
    now = DateTime(2026, 4, 12, 12);
    fakePlatform = FakeFlutterDefenderPlatform();
    FlutterDefenderPlatform.instance = fakePlatform;
    defender = FlutterDefender.instance;
    defender.debugSetNowProvider(() => now);
    await defender.init(ignoreScreenBlocking: false);
  });

  tearDown(() {
    defender.dispose();
    FlutterDefenderPlatform.instance = PigeonFlutterDefenderPlatform();
  });

  testWidgets(
    'init wires native callbacks and pause persists lifecycle state',
        (WidgetTester tester) async {
      expect(fakePlatform.callbacks, isNotNull);
      expect(fakePlatform.protectionCalls, isEmpty);

      defender.setAuthenticated(true);
      defender.didChangeAppLifecycleState(AppLifecycleState.paused);

      expect(fakePlatform.savedSnapshots, isNotEmpty);
      expect(fakePlatform.savedSnapshots.last.wasAuthenticated, isTrue);
    },
  );

  testWidgets('platform failures remain fail-open by default', (
      WidgetTester tester,
      ) async {
    fakePlatform.throwOnSetProtectionState = true;

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isFalse);
    expect(find.text('secure'), findsOneWidget);
  });

  testWidgets('ignoreScreenBlocking keeps guarded content visible', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(ignoreScreenBlocking: true);

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Policy violations are detected but never block the guarded screen.
    fakePlatform.emitScreenCaptureChanged(true);
    fakePlatform.emitOverlayViolation();
    fakePlatform.emitForegroundStateChanged(false);
    fakePlatform.emitScreenshot();
    await tester.pumpAndSettle();

    expect(defender.screenBlockingIgnored, isTrue);
    expect(defender.hasBlockingOverlay, isFalse);
    expect(defender.shouldConcealGuardedContent, isFalse);
    expect(find.byType(BlockingScreen), findsNothing);
    expect(find.text('secure'), findsOneWidget);
    // Native hardening (FLAG_SECURE / secure surface) is never enabled either,
    // so screenshots are not blocked.
    expect(fakePlatform.protectionCalls, isNot(contains((true, true))));
  });

  testWidgets(
    'switching ignoreScreenBlocking on while a guard is active disables native protection',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      await defender.init(ignoreScreenBlocking: false);

      await tester.pumpWidget(
        const MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Native protection should be active initially.
      expect(fakePlatform.protectionCalls, contains((true, true)));
      expect(fakePlatform.protectionCalls.last, equals((true, true)));

      // Re-initialize with ignoreScreenBlocking: true while the guard is still active.
      await defender.init(ignoreScreenBlocking: true);
      await tester.pumpAndSettle();

      expect(defender.screenBlockingIgnored, isTrue);
      // Explicitly disabled via setProtectionState(false, false).
      expect(fakePlatform.protectionCalls.last, equals((false, false)));
    },
  );

  for (final bool ignoreBlocking in <bool>[true, false]) {
    testWidgets(
      ignoreBlocking
          ? 'failed native disable is retried while screen blocking is ignored'
          : 'failed native disable is retried after the last guard leaves',
      (WidgetTester tester) async {
        await defender.init();
        await tester.pumpWidget(
          const MaterialApp(
            home: FlutterDefenderSensitiveGuard(
              child: Scaffold(body: Text('secure')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(fakePlatform.nativeSecureActive, isTrue);

        fakePlatform.throwOnSetProtectionState = true;
        if (ignoreBlocking) {
          await defender.init(ignoreScreenBlocking: true);
        } else {
          await tester.pumpWidget(const MaterialApp(home: Text('public')));
        }
        await tester.pumpAndSettle();
        expect(fakePlatform.nativeSecureActive, isTrue);

        fakePlatform.throwOnSetProtectionState = false;
        fakePlatform.emitForegroundStateChanged(true);
        await tester.pumpAndSettle();

        expect(fakePlatform.protectionCalls.last, (false, false));
        expect(fakePlatform.nativeSecureActive, isFalse);
      },
    );
  }

  testWidgets(
    'switching ignoreScreenBlocking on while a native enable is pending leaves protection disabled',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      await defender.init(ignoreScreenBlocking: false);
      fakePlatform.protectionCalls.clear();
      final Completer<void> enableGate = Completer<void>();
      fakePlatform.setProtectionStateGate = enableGate;

      await tester.pumpWidget(
        const MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pump();
      expect(
        fakePlatform.protectionCalls,
        equals(<(bool, bool)>[(true, true)]),
      );
      expect(fakePlatform.nativeSecureActive, isFalse);

      unawaited(defender.init(ignoreScreenBlocking: true));
      await tester.pump();
      enableGate.complete();
      await tester.pumpAndSettle();

      expect(defender.screenBlockingIgnored, isTrue);
      expect(fakePlatform.protectionCalls.last, equals((false, false)));
      expect(fakePlatform.nativeSecureActive, isFalse);
      expect(find.text('secure'), findsOneWidget);
    },
  );

  testWidgets(
    'removing the last guard while a native enable is pending leaves protection disabled',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      await defender.init(ignoreScreenBlocking: true);

      await tester.pumpWidget(
        const MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      fakePlatform.protectionCalls.clear();

      final Completer<void> enableGate = Completer<void>();
      fakePlatform.setProtectionStateGate = enableGate;
      unawaited(defender.init(ignoreScreenBlocking: false));
      await tester.pump();
      expect(
        fakePlatform.protectionCalls,
        equals(<(bool, bool)>[(true, true)]),
      );

      await tester.pumpWidget(const MaterialApp(home: Text('public')));
      await tester.pump();
      enableGate.complete();
      await tester.pumpAndSettle();

      expect(fakePlatform.protectionCalls.last, equals((false, false)));
      expect(fakePlatform.nativeSecureActive, isFalse);
    },
  );

  testWidgets(
    'ignoreScreenBlocking does not notify listeners during build when the last guard leaves',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      await defender.init(ignoreScreenBlocking: true);

      final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          builder: (BuildContext context, Widget? child) => Column(
            children: <Widget>[
              ListenableBuilder(
                listenable: defender,
                builder: (BuildContext context, Widget? _) =>
                const Text('listener'),
              ),
              Expanded(child: child!),
            ],
          ),
          home: const FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) =>
            const Scaffold(body: Text('public')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('public'), findsOneWidget);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('secure'), findsOneWidget);
      expect(fakePlatform.protectionCalls, isNot(contains((true, true))));

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          builder: (BuildContext context, Widget? child) => Column(
            children: <Widget>[
              ListenableBuilder(
                listenable: defender,
                builder: (BuildContext context, Widget? _) =>
                const Text('listener'),
              ),
              Expanded(child: child!),
            ],
          ),
          home: const Scaffold(body: Text('public')),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('secure'), findsNothing);
    },
  );

  testWidgets('strict platform failure policy blocks guarded content', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      failClosedOnPlatformError: true,
      ignoreScreenBlocking: false,
    );
    fakePlatform.throwOnSetProtectionState = true;

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isTrue);
    expect(
      find.text(FlutterDefenderMessages.protectionUnavailable),
      findsOneWidget,
    );

    fakePlatform.throwOnSetProtectionState = false;
    fakePlatform.emitForegroundStateChanged(true);
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isFalse);
    expect(find.text('secure'), findsOneWidget);
  });

  testWidgets(
    'window focus loss conceals guarded content without blocking or timeout',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      final DateTime base = DateTime(2026, 4, 12, 12);
      defender.debugSetNowProvider(() => base);
      var logoutCalls = 0;
      await defender.init(
        authenticatedBackgroundTimeoutSeconds: 1,
        ignoreScreenBlocking: false,
        onLogoutRequested: () {
          logoutCalls += 1;
        },
      );
      defender.setAuthenticated(true);

      await tester.pumpWidget(
        const MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      fakePlatform.emitWindowFocusChanged(false);
      await tester.pump();

      expect(defender.shouldConcealGuardedContent, isTrue);
      expect(defender.hasBlockingOverlay, isFalse);
      expect(
        find.text(FlutterDefenderMessages.protectedContentHidden),
        findsOneWidget,
      );
      expect(
        find.text(FlutterDefenderMessages.foregroundRequired),
        findsNothing,
      );

      defender.debugSetNowProvider(() => base.add(const Duration(seconds: 30)));
      fakePlatform.emitWindowFocusChanged(true);
      await tester.pumpAndSettle();

      expect(logoutCalls, 0);
      expect(defender.shouldConcealGuardedContent, isFalse);
      expect(
        find.text(FlutterDefenderMessages.protectedContentHidden),
        findsNothing,
      );
    },
  );

  testWidgets(
    'android inactive system prompt does not trigger blocking or timeout',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      final DateTime base = DateTime(2026, 4, 12, 12);
      defender.debugSetNowProvider(() => base);
      var logoutCalls = 0;
      await defender.init(
        authenticatedBackgroundTimeoutSeconds: 1,
        ignoreScreenBlocking: false,
        onLogoutRequested: () {
          logoutCalls += 1;
        },
      );
      defender.setAuthenticated(true);

      await tester.pumpWidget(
        const MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
      defender.debugSetNowProvider(() => base.add(const Duration(seconds: 30)));
      await tester.pump();

      expect(find.text('secure'), findsOneWidget);
      expect(defender.hasBlockingOverlay, isFalse);

      defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(logoutCalls, 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  group('runSystemPrompt', () {
    Future<void> pumpGuard(
      WidgetTester tester, {
      VoidCallback? onLogoutRequested,
    }) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      await defender.init(
        authenticatedBackgroundTimeoutSeconds: 1,
        ignoreScreenBlocking: false,
        onLogoutRequested: onLogoutRequested,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            placeholderBuilder: (_) => const Text('hidden'),
            child: const Scaffold(body: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      fakePlatform.protectionCalls.clear();
    }

    // iOS reports Face ID as both a native and a Dart inactive transition.
    void resignActive() {
      fakePlatform.runtimeState.isForeground = false;
      fakePlatform.emitForegroundStateChanged(false);
      defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
    }

    void becomeActive() {
      fakePlatform.runtimeState.isForeground = true;
      fakePlatform.emitForegroundStateChanged(true);
      defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    }

    void expectVisible() {
      expect(defender.hasBlockingOverlay, isFalse);
      expect(defender.shouldConcealGuardedContent, isFalse);
      expect(find.text('hidden'), findsNothing);
    }

    testWidgets(
      'keeps guarded content visible behind Face ID',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        defender
          ..debugSetNowProvider(() => base)
          ..setAuthenticated(true);
        final Completer<bool> prompt = Completer<bool>();
        final Future<bool> result = defender.runSystemPrompt(
          () => prompt.future,
        );

        resignActive();
        await tester.pump(const Duration(seconds: 5));
        expectVisible();
        expect(fakePlatform.nativeSecureActive, isTrue);
        expect(fakePlatform.protectionCalls, isEmpty);

        // The result arrives before the app becomes active again.
        prompt.complete(true);
        expect(await result, isTrue);
        await tester.pump(const Duration(milliseconds: 500));
        expectVisible();

        defender.debugSetNowProvider(
          () => base.add(const Duration(seconds: 30)),
        );
        becomeActive();
        await tester.pump(const Duration(seconds: 2));
        expectVisible();
        expect(logoutCalls, 0);

        // Later interruptions are concealed as usual.
        resignActive();
        await tester.pump();
        expect(defender.hasBlockingOverlay, isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'keeps guarded content visible behind the fingerprint sheet',
      (WidgetTester tester) async {
        await pumpGuard(tester);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );

        fakePlatform.emitWindowFocusChanged(false);
        await tester.pump(const Duration(seconds: 5));
        expectVisible();

        prompt.complete();
        await result;
        fakePlatform.emitWindowFocusChanged(true);
        await tester.pump(const Duration(seconds: 2));
        expectVisible();

        fakePlatform.emitWindowFocusChanged(false);
        await tester.pump();
        expect(find.text('hidden'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('still blocks screenshots, recording, and overlays', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      final Completer<void> prompt = Completer<void>();
      final Future<void> result = defender.runSystemPrompt(() => prompt.future);
      fakePlatform.emitWindowFocusChanged(false);

      fakePlatform.emitScreenshot();
      await tester.pump();
      expect(find.text(FlutterDefenderMessages.screenshotsBlocked), findsOne);
      await tester.pump(const Duration(seconds: 3));
      expectVisible();

      fakePlatform.emitScreenCaptureChanged(true);
      await tester.pump();
      expect(find.text(FlutterDefenderMessages.screenCaptureBlocked), findsOne);
      fakePlatform.emitScreenCaptureChanged(false);
      await tester.pump();
      expectVisible();

      fakePlatform.emitOverlayViolation();
      await tester.pump();
      expect(find.text(FlutterDefenderMessages.overlaysBlocked), findsOne);

      expect(fakePlatform.nativeSecureActive, isTrue);
      expect(fakePlatform.protectionCalls, isEmpty);
      prompt.complete();
      await result;
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'conceals at once when the app is backgrounded during a prompt',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        defender
          ..debugSetNowProvider(() => base)
          ..setAuthenticated(true);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );
        resignActive();
        defender.didChangeAppLifecycleState(AppLifecycleState.hidden);
        expect(defender.shouldConcealGuardedContent, isTrue);
        expect(defender.hasBlockingOverlay, isTrue);
        defender.didChangeAppLifecycleState(AppLifecycleState.paused);

        defender.debugSetNowProvider(
          () => base.add(const Duration(seconds: 30)),
        );
        prompt.complete();
        await result;
        becomeActive();
        await tester.pumpAndSettle();
        expect(logoutCalls, 1);
        expect(defender.hasBlockingOverlay, isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('stops relaxing once the prompt closes, before the call ends', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      // For example a login request that follows the prompt in the same call.
      final Completer<void> login = Completer<void>();
      final Future<void> result = defender.runSystemPrompt(() => login.future);
      fakePlatform.emitWindowFocusChanged(false);
      fakePlatform.emitWindowFocusChanged(true);

      // A retry prompt within the grace period is still covered.
      await tester.pump(const Duration(milliseconds: 500));
      fakePlatform.emitWindowFocusChanged(false);
      await tester.pump(const Duration(seconds: 3));
      expectVisible();
      fakePlatform.emitWindowFocusChanged(true);
      await tester.pump(const Duration(seconds: 2));

      fakePlatform.emitWindowFocusChanged(false);
      await tester.pump();
      expect(find.text('hidden'), findsOneWidget);
      login.complete();
      await result;
    });

    testWidgets(
      'an Android activity pause during a prompt still expires the session',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        defender
          ..debugSetNowProvider(() => base)
          ..setAuthenticated(true);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );
        fakePlatform.emitWindowFocusChanged(false);

        // Flutter never reports paused for this pause.
        fakePlatform.runtimeState.isForeground = false;
        fakePlatform.emitForegroundStateChanged(false);
        await tester.pump();
        expect(
          fakePlatform.lifecycleSnapshot.lastBackgroundedAtMs,
          base.millisecondsSinceEpoch,
        );
        defender.debugSetNowProvider(
          () => base.add(const Duration(seconds: 30)),
        );
        fakePlatform.runtimeState.isForeground = true;
        fakePlatform.emitForegroundStateChanged(true);
        await tester.pump();
        expect(logoutCalls, 1);

        prompt.complete();
        await result;
        await tester.pump(const Duration(seconds: 2));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'a second pause signal during a prompt keeps the first background time',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        void setTime(Duration elapsed) =>
            defender.debugSetNowProvider(() => base.add(elapsed));
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        setTime(Duration.zero);
        defender.setAuthenticated(true);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );

        // The native pause comes first, and Flutter reports it much later.
        fakePlatform.runtimeState.isForeground = false;
        fakePlatform.emitForegroundStateChanged(false);
        setTime(const Duration(seconds: 30));
        defender
          ..didChangeAppLifecycleState(AppLifecycleState.hidden)
          ..didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(
          fakePlatform.lifecycleSnapshot.lastBackgroundedAtMs,
          base.millisecondsSinceEpoch,
        );
        setTime(const Duration(milliseconds: 30500));
        becomeActive();
        await tester.pump();
        expect(logoutCalls, 1);

        // The next short pause counts from its own start.
        setTime(const Duration(seconds: 60));
        fakePlatform.emitForegroundStateChanged(false);
        setTime(const Duration(milliseconds: 60500));
        becomeActive();
        await tester.pump();
        expect(logoutCalls, 1);

        prompt.complete();
        await result;
        await tester.pump(const Duration(seconds: 2));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'losing only focus to a prompt does not expire the session',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        defender
          ..debugSetNowProvider(() => base)
          ..setAuthenticated(true);
        await defender.runSystemPrompt(() async {
          fakePlatform.emitWindowFocusChanged(false);
          defender.debugSetNowProvider(
            () => base.add(const Duration(seconds: 30)),
          );
          fakePlatform.emitWindowFocusChanged(true);
        });
        await tester.pump(const Duration(seconds: 2));
        expect(logoutCalls, 0);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('a guarded screen opened during a prompt is concealed', (
      WidgetTester tester,
    ) async {
      for (final bool focusLostFirst in <bool>[false, true]) {
        await pumpGuard(tester);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );
        if (focusLostFirst) {
          fakePlatform.emitWindowFocusChanged(false);
          await tester.pump();
          expectVisible();
        }
        unawaited(
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => FlutterDefenderSensitiveGuard(
                    placeholderBuilder: (_) => const Text('hidden'),
                    child: const Scaffold(body: Text('other')),
                  ),
                ),
              ),
        );
        await tester.pumpAndSettle();
        if (!focusLostFirst) {
          fakePlatform.emitWindowFocusChanged(false);
          await tester.pump();
        }
        expect(find.text('secure'), findsNothing);
        expect(find.text('hidden'), findsOneWidget);

        // The old prompt cannot affect one started by the new screen.
        fakePlatform.emitWindowFocusChanged(true);
        final Completer<void> newPrompt = Completer<void>();
        final Future<void> newResult = defender.runSystemPrompt(
          () => newPrompt.future,
        );
        fakePlatform.emitWindowFocusChanged(false);
        prompt.complete();
        await result;
        await tester.pump(const Duration(seconds: 3));
        expectVisible();

        newPrompt.complete();
        await newResult;
        fakePlatform.emitWindowFocusChanged(true);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      }
    });

    testWidgets('a second guard appearing during a prompt ends the exception', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      final Completer<void> prompt = Completer<void>();
      final Future<void> result = defender.runSystemPrompt(() => prompt.future);
      fakePlatform.emitWindowFocusChanged(false);
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            placeholderBuilder: (_) => const Text('hidden'),
            child: const Scaffold(
              body: FlutterDefenderSecureContentGuard(child: Text('balance')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(defender.shouldConcealGuardedContent, isTrue);
      expect(find.text('hidden'), findsOneWidget);
      prompt.complete();
      await result;
    });

    testWidgets('an unresolved prompt stops being trusted after 60 seconds', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      final Completer<void> prompt = Completer<void>();
      final Future<void> result = defender.runSystemPrompt(() => prompt.future);

      // Retries, focus changes, and overlapping prompts do not extend it.
      for (int i = 0; i < 5; i++) {
        fakePlatform.emitWindowFocusChanged(false);
        await tester.pump(const Duration(milliseconds: 11500));
        expectVisible();
        fakePlatform.emitWindowFocusChanged(true);
        await tester.pump(const Duration(milliseconds: 200));
      }
      final Completer<void> overlapping = Completer<void>();
      final Future<void> overlappingResult = defender.runSystemPrompt(
        () => overlapping.future,
      );
      fakePlatform.emitWindowFocusChanged(false);
      await tester.pump(const Duration(seconds: 1));
      expectVisible();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(defender.shouldConcealGuardedContent, isTrue);
      expect(find.text('hidden'), findsOneWidget);

      prompt.complete();
      overlapping.complete();
      await result;
      await overlappingResult;
      await tester.pump();
      expect(find.text('hidden'), findsOneWidget);
    });

    testWidgets(
      'iOS inactivity counts as background time once the prompt expires',
      (WidgetTester tester) async {
        final DateTime base = DateTime(2026, 4, 12, 12);
        var logoutCalls = 0;
        await pumpGuard(tester, onLogoutRequested: () => logoutCalls += 1);
        defender
          ..debugSetNowProvider(() => base)
          ..setAuthenticated(true);
        final Completer<void> prompt = Completer<void>();
        final Future<void> result = defender.runSystemPrompt(
          () => prompt.future,
        );
        resignActive();
        await tester.pump(const Duration(seconds: 61));
        await tester.pump();
        expect(defender.hasBlockingOverlay, isTrue);

        defender.debugSetNowProvider(
          () => base.add(const Duration(seconds: 30)),
        );
        becomeActive();
        await tester.pumpAndSettle();
        expect(logoutCalls, 1);
        prompt.complete();
        await result;
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('conceals if the app stays inactive after the prompt ends', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      final Completer<void> prompt = Completer<void>();
      final Future<void> result = defender.runSystemPrompt(() => prompt.future);
      resignActive();
      prompt.completeError(StateError('cancelled'));
      await expectLater(result, throwsStateError);
      await tester.pump(const Duration(milliseconds: 500));
      expectVisible();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(defender.hasBlockingOverlay, isTrue);
    });
  });

  testWidgets('overlay violation keeps the overlay-specific message', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      blockingScreenBuilder: (String message) => Center(child: Text(message)),
      ignoreScreenBlocking: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
        FlutterDefenderLocalizations.localizationsDelegates,
        supportedLocales: FlutterDefenderLocalizations.supportedLocales,
        home: const FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitOverlayViolation();
    fakePlatform.emitForegroundStateChanged(false);
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isTrue);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.overlaysBlocked,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.foregroundRequired,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('overlay violation recovers without unregistering the guard', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      blockingScreenBuilder: (String message) => Center(child: Text(message)),
      ignoreScreenBlocking: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
        FlutterDefenderLocalizations.localizationsDelegates,
        supportedLocales: FlutterDefenderLocalizations.supportedLocales,
        home: const FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitOverlayViolation();
    await tester.pump();

    expect(defender.hasBlockingOverlay, isTrue);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.overlaysBlocked,
        ),
      ),
      findsOneWidget,
    );

    fakePlatform.emitOverlayCleared();
    await tester.pump();

    expect(defender.hasBlockingOverlay, isFalse);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.overlaysBlocked,
        ),
      ),
      findsNothing,
    );
    expect(find.text('secure'), findsOneWidget);
  });

  testWidgets('default blocking overlay scrolls in constrained guards', (
      WidgetTester tester,
      ) async {
    await tester.binding.setSurfaceSize(const Size(320, 200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(ignoreScreenBlocking: false);

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(
            body: ColoredBox(
              color: Colors.white,
              child: Center(child: Text('secure')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitOverlayViolation();
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isTrue);
    expect(tester.takeException(), isNull);
    final Finder scrollableFinder = find.descendant(
      of: find.byType(BlockingScreen),
      matching: find.byType(Scrollable),
    );
    final ScrollPosition position = tester
        .state<ScrollableState>(scrollableFinder)
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    final Finder hitTestableScrollable = scrollableFinder.hitTestable();
    expect(hitTestableScrollable, findsOneWidget);

    await tester.drag(hitTestableScrollable, const Offset(0, -80));
    await tester.pumpAndSettle();

    expect(position.pixels, greaterThan(0));
  });

  testWidgets('foreground message appears for an actual background signal', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      blockingScreenBuilder: (String message) => Center(child: Text(message)),
      ignoreScreenBlocking: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
        FlutterDefenderLocalizations.localizationsDelegates,
        supportedLocales: FlutterDefenderLocalizations.supportedLocales,
        home: const FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitForegroundStateChanged(false);
    await tester.pumpAndSettle();

    expect(defender.hasBlockingOverlay, isTrue);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.foregroundRequired,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.overlaysBlocked,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('blocking overlay prevents interaction for custom builders', (
      WidgetTester tester,
      ) async {
    var tapped = 0;

    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      blockingScreenBuilder: (String message) => Center(child: Text(message)),
      ignoreScreenBlocking: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
        FlutterDefenderLocalizations.localizationsDelegates,
        supportedLocales: FlutterDefenderLocalizations.supportedLocales,
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  tapped += 1;
                },
                child: const Text('tap me'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitScreenCaptureChanged(true);
    await tester.pumpAndSettle();

    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.screenCaptureBlocked,
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('tap me'), findsOneWidget);

    await tester.tap(find.text('tap me'), warnIfMissed: false);
    await tester.pump();

    expect(tapped, 0);
  });

  testWidgets(
    'iOS inactive lifecycle conceals guarded content immediately',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            child: const Scaffold(body: Text('secret')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(defender.shouldConcealGuardedContent, isFalse);

      defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump();

      expect(defender.shouldConcealGuardedContent, isTrue);
      expect(
        find.text(FlutterDefenderMessages.protectedContentHidden),
        findsOneWidget,
      );

      defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();

      expect(defender.shouldConcealGuardedContent, isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'resume clears inactive shield while native refresh is pending',
        (WidgetTester tester) async {
      expect(defender.shouldConcealGuardedContent, isFalse);

      defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump();

      expect(defender.shouldConcealGuardedContent, isTrue);

      fakePlatform.getRuntimeStateCompleter =
          Completer<pigeon.NativeRuntimeState>();
      defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();

      expect(defender.shouldConcealGuardedContent, isFalse);

      fakePlatform.getRuntimeStateCompleter!.complete(
        fakePlatform.runtimeState,
      );
      fakePlatform.getRuntimeStateCompleter = null;
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('guard removed while registration is pending is unregistered', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init();
    fakePlatform.protectionCalls.clear();
    final Completer<void> enableGate = Completer<void>();
    fakePlatform.setProtectionStateGate = enableGate;

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secret')),
        ),
      ),
    );
    await tester.pump();
    expect(fakePlatform.protectionCalls, equals(<(bool, bool)>[(true, true)]));

    await tester.pumpWidget(const SizedBox.shrink());
    enableGate.complete();
    await tester.pumpAndSettle();

    expect(fakePlatform.protectionCalls.last, equals((false, false)));
    expect(fakePlatform.nativeSecureActive, isFalse);

    // A screen-capture signal only blocks while a guard is still registered.
    fakePlatform.emitScreenCaptureChanged(true);
    await tester.pumpAndSettle();
    expect(defender.hasBlockingOverlay, isFalse);
  });

  testWidgets('guard that leaves and returns while registration is pending '
      'stays registered', (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init();
    fakePlatform.protectionCalls.clear();
    final Completer<void> enableGate = Completer<void>();
    fakePlatform.setProtectionStateGate = enableGate;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secret')),
        ),
      ),
    );
    await tester.pump();

    unawaited(
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('next')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();

    enableGate.complete();
    await tester.pumpAndSettle();

    expect(fakePlatform.protectionCalls.last, equals((true, true)));
    expect(fakePlatform.nativeSecureActive, isTrue);
    expect(find.text('secret'), findsOneWidget);

    fakePlatform.emitScreenCaptureChanged(true);
    await tester.pumpAndSettle();
    expect(defender.hasBlockingOverlay, isTrue);
  });

  testWidgets('guard built inactive registers once it becomes active', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init();
    fakePlatform.protectionCalls.clear();

    Widget buildApp({required bool enabled}) => TickerMode(
      enabled: enabled,
      child: const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secret')),
        ),
      ),
    );

    await tester.pumpWidget(buildApp(enabled: false));
    await tester.pumpAndSettle();
    expect(fakePlatform.protectionCalls, isEmpty);
    expect(fakePlatform.nativeSecureActive, isFalse);

    await tester.pumpWidget(buildApp(enabled: true));
    await tester.pumpAndSettle();

    expect(fakePlatform.protectionCalls, equals(<(bool, bool)>[(true, true)]));
    expect(fakePlatform.nativeSecureActive, isTrue);
    expect(find.text('secret'), findsOneWidget);
    expect(
      find.text(FlutterDefenderMessages.protectedContentHidden),
      findsNothing,
    );
  });

  testWidgets('secure content guard conceals only its own subtree', (
      WidgetTester tester,
      ) async {
    var outsideTaps = 0;
    var insideTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              ElevatedButton(
                onPressed: () {
                  outsideTaps += 1;
                },
                child: const Text('outside action'),
              ),
              SizedBox(
                width: 280,
                height: 180,
                child: FlutterDefenderSecureContentGuard(
                  child: ElevatedButton(
                    onPressed: () {
                      insideTaps += 1;
                    },
                    child: const Text('inside secret'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fakePlatform.emitScreenCaptureChanged(true);
    await tester.pump();

    expect(
      find.text(FlutterDefenderMessages.protectedContentHidden),
      findsOneWidget,
    );
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.screenCaptureBlocked,
        ),
      ),
      findsNothing,
    );

    await tester.tap(find.text('outside action'));
    await tester.tap(find.text('inside secret'), warnIfMissed: false);
    await tester.pump();

    expect(outsideTaps, 1);
    expect(insideTaps, 0);
  });

  testWidgets('proxy vpn and rasp signals do not block by default', (
      WidgetTester tester,
      ) async {
    fakePlatform.advancedSecuritySignals = pigeon.AdvancedSecuritySignals(
      rootedOrJailbroken: false,
      proxyEnabled: true,
      vpnEnabled: true,
      debuggerAttached: true,
      tamperingDetected: true,
      tamperingDetails: 'debugger,hooking',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(defender.shouldConcealGuardedContent, isFalse);
    expect(find.text('secure'), findsOneWidget);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.proxyOrVpnBlocked,
        ),
      ),
      findsNothing,
    );
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.tamperingBlocked,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('explicit proxy vpn detection blocks guarded content', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(
      enableProxyVpnDetection: true,
      ignoreScreenBlocking: false,
    );
    fakePlatform.advancedSecuritySignals = pigeon.AdvancedSecuritySignals(
      rootedOrJailbroken: false,
      proxyEnabled: false,
      vpnEnabled: true,
      debuggerAttached: false,
      tamperingDetected: false,
      tamperingDetails: null,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(defender.shouldConcealGuardedContent, isTrue);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.proxyOrVpnBlocked,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('explicit rasp detection blocks debugger tampering signals', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(enableRaspDetection: true, ignoreScreenBlocking: false);
    fakePlatform.advancedSecuritySignals = pigeon.AdvancedSecuritySignals(
      rootedOrJailbroken: false,
      proxyEnabled: false,
      vpnEnabled: false,
      debuggerAttached: true,
      tamperingDetected: false,
      tamperingDetails: 'debugger',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(defender.shouldConcealGuardedContent, isTrue);
    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.tamperingBlocked,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('secure storage helper is fail-fast on platform errors', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    await defender.init(enableSecureStorageHelper: true);

    fakePlatform.throwOnSecureWrite = true;
    await expectLater(
      defender.secureWrite(key: 'token', value: '123'),
      throwsA(isA<PlatformException>()),
    );

    fakePlatform.throwOnSecureRead = true;
    await expectLater(
      defender.secureRead('token'),
      throwsA(isA<PlatformException>()),
    );

    fakePlatform.throwOnSecureDelete = true;
    await expectLater(
      defender.secureDelete('token'),
      throwsA(isA<PlatformException>()),
    );

    fakePlatform.throwOnSecureClearAll = true;
    await expectLater(
      defender.secureClearAll(),
      throwsA(isA<PlatformException>()),
    );
  });

  testWidgets(
    'cold-start authenticated timeout clears secure storage before logout',
        (WidgetTester tester) async {
      defender.dispose();
      defender = FlutterDefender.instance;
      final DateTime base = DateTime(2026, 4, 12, 12);
      defender.debugSetNowProvider(() => base);
      final int oldTimestamp = base
          .subtract(const Duration(seconds: 200))
          .millisecondsSinceEpoch;
      fakePlatform.lifecycleSnapshot = pigeon.LifecycleSnapshot(
        lastBackgroundedAtMs: oldTimestamp,
        wasAuthenticated: true,
        activeGuardKind: pigeon.DefenderGuardKind.none,
      );
      var logoutCalls = 0;
      await defender.init(
        authenticatedBackgroundTimeoutSeconds: 20,
        enableSecureStorageHelper: true,
        clearSecureStorageOnLogout: true,
        onLogoutRequested: () {
          logoutCalls += 1;
        },
      );

      expect(fakePlatform.secureClearAllCallCount, 1);
      expect(logoutCalls, 1);
    },
  );

  testWidgets('authenticated timeout fires at configured boundary', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    final DateTime base = DateTime(2026, 4, 12, 12);
    defender.debugSetNowProvider(() => base);
    var logoutCalls = 0;
    await defender.init(
      authenticatedBackgroundTimeoutSeconds: 20,
      onLogoutRequested: () {
        logoutCalls += 1;
      },
    );

    defender.setAuthenticated(true);
    defender.didChangeAppLifecycleState(AppLifecycleState.paused);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 20)));
    defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();

    expect(logoutCalls, 1);
  });

  testWidgets('android resume sequence preserves original background time', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    final DateTime base = DateTime(2026, 4, 12, 12);
    defender.debugSetNowProvider(() => base);
    var logoutCalls = 0;
    await defender.init(
      authenticatedBackgroundTimeoutSeconds: 20,
      onLogoutRequested: () {
        logoutCalls += 1;
      },
    );

    defender.setAuthenticated(true);
    defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
    defender.didChangeAppLifecycleState(AppLifecycleState.hidden);
    defender.didChangeAppLifecycleState(AppLifecycleState.paused);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 20)));
    defender.didChangeAppLifecycleState(AppLifecycleState.hidden);
    defender.didChangeAppLifecycleState(AppLifecycleState.inactive);
    defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();

    expect(logoutCalls, 1);
  });

  testWidgets('native foreground callback applies authenticated timeout', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    final DateTime base = DateTime(2026, 4, 12, 12);
    defender.debugSetNowProvider(() => base);
    var logoutCalls = 0;
    await defender.init(
      authenticatedBackgroundTimeoutSeconds: 20,
      onLogoutRequested: () {
        logoutCalls += 1;
      },
    );

    defender.setAuthenticated(true);
    fakePlatform.emitForegroundStateChanged(false);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 20)));
    fakePlatform.emitForegroundStateChanged(true);
    await tester.pump();

    expect(logoutCalls, 1);
  });

  testWidgets('current authenticated timeout overrides deprecated alias', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    final DateTime base = DateTime(2026, 4, 12, 12);
    defender.debugSetNowProvider(() => base);
    var logoutCalls = 0;
    await defender.init(
      authenticatedBackgroundTimeoutSeconds: 20,
      // ignore: deprecated_member_use_from_same_package
      pinBackgroundTimeoutSeconds: 10,
      onLogoutRequested: () {
        logoutCalls += 1;
      },
    );

    defender.setAuthenticated(true);
    defender.didChangeAppLifecycleState(AppLifecycleState.paused);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 10)));
    defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(logoutCalls, 0);

    defender.didChangeAppLifecycleState(AppLifecycleState.paused);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 30)));
    defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(logoutCalls, 1);
  });

  testWidgets('otp timeout pops guard at configured boundary', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;
    final DateTime base = DateTime(2026, 4, 12, 12);
    defender.debugSetNowProvider(() => base);
    await defender.init(otpBackgroundTimeoutSeconds: 10);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const FlutterDefenderOtpGuard(
                        child: Scaffold(body: Text('otp')),
                      ),
                    ),
                  );
                },
                child: const Text('open otp'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('open otp'));
    await tester.pumpAndSettle();
    expect(find.text('otp'), findsOneWidget);

    defender.didChangeAppLifecycleState(AppLifecycleState.paused);
    defender.debugSetNowProvider(() => base.add(const Duration(seconds: 10)));
    defender.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('otp'), findsNothing);
  });

  testWidgets('latest init call wins under concurrent calls', (
      WidgetTester tester,
      ) async {
    defender.dispose();
    defender = FlutterDefender.instance;

    final Future<void> initA = defender.init(
      enableForegroundCheck: true,
      ignoreScreenBlocking: false,
    );
    final Future<void> initB = defender.init(
      enableForegroundCheck: false,
      ignoreScreenBlocking: false,
    );
    await Future.wait(<Future<void>>[initA, initB]);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
        FlutterDefenderLocalizations.localizationsDelegates,
        supportedLocales: FlutterDefenderLocalizations.supportedLocales,
        home: const FlutterDefenderSensitiveGuard(
          child: Scaffold(body: Text('secure')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    fakePlatform.emitForegroundStateChanged(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text(
        FlutterDefenderMessages.stringFor(
          FlutterDefenderMessageId.foregroundRequired,
        ),
      ),
      findsNothing,
    );
  });
  for (final bool removeGuard in <bool>[false, true]) {
    testWidgets(
      removeGuard
          ? 'guard disposal does not notify widgets while the tree is locked'
          : 'guard deactivation does not notify widgets during build',
      (WidgetTester tester) async {
        // With native protection unavailable, unregistering the last guard
        // takes the synchronous policy path used in the reported crashes.
        await defender.init();
        fakePlatform.throwOnSetProtectionState = true;
        final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
        addTearDown(enabled.dispose);

        await tester.pumpWidget(
          AnimatedBuilder(
            animation: defender,
            builder: (BuildContext context, Widget? child) => MaterialApp(
              home: ValueListenableBuilder<bool>(
                valueListenable: enabled,
                builder: (BuildContext context, bool value, Widget? child) {
                  if (removeGuard && !value) {
                    return const Text('unguarded');
                  }
                  return TickerMode(
                    enabled: value,
                    child: const FlutterDefenderSensitiveGuard(
                      child: Scaffold(body: Text('secure')),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        enabled.value = false;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(defender.hasBlockingOverlay, isFalse);

        if (!removeGuard) {
          fakePlatform.throwOnSetProtectionState = false;
          enabled.value = true;
          await tester.pumpAndSettle();
          expect(fakePlatform.protectionCalls.last, (true, true));
          expect(defender.shouldConcealGuardedContent, isFalse);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('blocking screen text is styled without a Material ancestor', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BlockingScreen(message: 'message', title: 'title')),
    );
    for (final String text in <String>['title', 'message']) {
      final TextStyle style = tester
          .widget<RichText>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      expect(style.decoration, isNot(TextDecoration.underline));
      expect(style.fontFamily, isNot('monospace'));
    }
  });

  group('protection style', () {
    Future<void> pumpGuard(WidgetTester tester, {Widget? guard}) async {
      await tester.pumpWidget(
        MaterialApp(
          home:
              guard ??
              const FlutterDefenderSensitiveGuard(
                child: Scaffold(body: Text('secure')),
              ),
        ),
      );
      await tester.pumpAndSettle();
    }

    double contentOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text('secure'), matching: find.byType(Opacity))
              .first,
        )
        .opacity;

    Color blockingBackground(WidgetTester tester) => tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(BlockingScreen),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;

    void expectOpaqueCover(WidgetTester tester, Finder content) {
      final Iterable<ColoredBox> boxes = tester.widgetList<ColoredBox>(
        find.ancestor(of: content, matching: find.byType(ColoredBox)),
      );
      expect(
        boxes.any(
          (ColoredBox box) =>
              box.color == FlutterDefenderUiTheme.defaults.backgroundColor,
        ),
        isTrue,
      );
    }

    testWidgets('solid is the default and hides content completely', (
      WidgetTester tester,
    ) async {
      await pumpGuard(tester);
      fakePlatform.emitScreenCaptureChanged(true);
      await tester.pumpAndSettle();

      expect(find.byType(BlockingScreen), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(contentOpacity(tester), 0);
      expect(
        blockingBackground(tester),
        FlutterDefenderUiTheme.defaults.backgroundColor,
      );
    });

    testWidgets('blur covers the blocking screen and still absorbs input', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      await pumpGuard(
        tester,
        guard: FlutterDefenderSensitiveGuard(
          child: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => taps += 1,
                child: const Text('secure'),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);

      fakePlatform.emitScreenCaptureChanged(true);
      await tester.pumpAndSettle();

      expect(find.byType(BlockingScreen), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        tester.getSize(find.byType(BackdropFilter)),
        tester.getSize(find.byType(FlutterDefenderSensitiveGuard)),
      );
      expect(contentOpacity(tester), 1);
      expect(blockingBackground(tester).a, lessThan(1));
      await tester.tap(find.text('secure'), warnIfMissed: false);
      expect(taps, 0);

      fakePlatform.emitScreenCaptureChanged(false);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('blur covers the whole screen around an inset guard', (
      WidgetTester tester,
    ) async {
      int backTaps = 0;
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      await pumpGuard(
        tester,
        guard: Scaffold(
          appBar: AppBar(
            title: const Text('title'),
            actions: <Widget>[
              IconButton(
                onPressed: () => backTaps += 1,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          body: const Padding(
            padding: EdgeInsets.all(24),
            child: FlutterDefenderSensitiveGuard(
              child: SizedBox.expand(child: Text('secure')),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.close));
      expect(backTaps, 1);

      for (final bool blocked in <bool>[true, false]) {
        if (blocked) {
          fakePlatform.emitScreenCaptureChanged(true);
        } else {
          fakePlatform.emitWindowFocusChanged(false);
        }
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(BackdropFilter)),
          tester.getRect(find.byType(MaterialApp)),
        );
        await tester.tap(find.byIcon(Icons.close), warnIfMissed: false);
        expect(backTaps, 1);

        fakePlatform.emitScreenCaptureChanged(false);
        fakePlatform.emitWindowFocusChanged(true);
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
      }
      await tester.tap(find.byIcon(Icons.close));
      expect(backTaps, 2);
    });

    testWidgets('blur works without an overlay above the guard', (
      WidgetTester tester,
    ) async {
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(),
            child: FlutterDefenderSensitiveGuard(child: Text('secure')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      fakePlatform.emitScreenCaptureChanged(true);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('blur covers the placeholder of a secure content guard', (
      WidgetTester tester,
    ) async {
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      await pumpGuard(
        tester,
        guard: const Scaffold(
          body: SizedBox(
            height: 200,
            child: FlutterDefenderSecureContentGuard(child: Text('secure')),
          ),
        ),
      );
      fakePlatform.emitWindowFocusChanged(false);
      await tester.pumpAndSettle();

      expect(
        find.byType(FlutterDefenderConcealmentPlaceholder),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byType(BackdropFilter)),
        tester.getSize(find.byType(FlutterDefenderSecureContentGuard)),
      );
    });

    testWidgets('blur stays behind a custom blocking screen', (
      WidgetTester tester,
    ) async {
      await defender.init(
        protectionStyle: FlutterDefenderProtectionStyle.blur,
        blockingScreenBuilder: (String message) => BlockingScreen(
          message: message,
          title: 'custom',
          theme: const FlutterDefenderUiTheme(backgroundColor: Colors.white),
        ),
      );
      await pumpGuard(tester);
      fakePlatform.emitScreenCaptureChanged(true);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BackdropFilter),
          matching: find.text('custom'),
        ),
        findsOneWidget,
      );
      expect(blockingBackground(tester).a, lessThan(1));
    });

    testWidgets('blur waits for native protection before showing content', (
      WidgetTester tester,
    ) async {
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      final Completer<void> gate = Completer<void>();
      fakePlatform.setProtectionStateGate = gate;
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterDefenderSensitiveGuard(
            placeholderBuilder: (_) => const Text('hidden'),
            child: const Scaffold(body: Text('secure')),
          ),
        ),
      );
      for (int i = 0; i < 3; i++) {
        expect(contentOpacity(tester), 0);
        expect(find.byType(BackdropFilter), findsNothing);
        expectOpaqueCover(tester, find.text('hidden'));
        await tester.pump(const Duration(milliseconds: 100));
      }

      gate.complete();
      await tester.pumpAndSettle();
      expect(contentOpacity(tester), 1);
      expect(find.text('hidden'), findsNothing);

      fakePlatform.emitWindowFocusChanged(false);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('blur falls back to an opaque cover if protection fails', (
      WidgetTester tester,
    ) async {
      for (final bool failClosed in <bool>[true, false]) {
        await defender.init(
          protectionStyle: FlutterDefenderProtectionStyle.blur,
          failClosedOnPlatformError: failClosed,
        );
        fakePlatform.throwOnSetProtectionState = true;
        await pumpGuard(tester);
        if (!failClosed) {
          expect(contentOpacity(tester), 1);
          fakePlatform.emitScreenCaptureChanged(true);
          await tester.pumpAndSettle();
        }
        expect(contentOpacity(tester), 0);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(
          blockingBackground(tester),
          FlutterDefenderUiTheme.defaults.backgroundColor,
        );
        expectOpaqueCover(tester, find.byType(BlockingScreen));

        fakePlatform.emitScreenCaptureChanged(false);
        fakePlatform.throwOnSetProtectionState = false;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('fail-closed runtime state errors also use the opaque cover', (
      WidgetTester tester,
    ) async {
      await defender.init(
        protectionStyle: FlutterDefenderProtectionStyle.blur,
        failClosedOnPlatformError: true,
      );
      fakePlatform.throwOnGetRuntimeState = true;
      await pumpGuard(tester);
      expect(find.byType(BlockingScreen), findsOneWidget);
      expect(contentOpacity(tester), 0);
      expect(find.byType(BackdropFilter), findsNothing);
      fakePlatform.throwOnGetRuntimeState = false;
    });

    testWidgets('compact blur leaves no readable corner pixels', (
      WidgetTester tester,
    ) async {
      const Key boundary = Key('boundary');
      const Color marker = Color(0xFFFF0000);
      const double size = 200;
      await defender.init(protectionStyle: FlutterDefenderProtectionStyle.blur);
      await pumpGuard(
        tester,
        guard: Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox.square(
              dimension: size,
              child: FlutterDefenderSecureContentGuard(
                child: ColoredBox(
                  color: const Color(0xFFFFFFFF),
                  child: Stack(
                    children: <Widget>[
                      for (final Alignment corner in <Alignment>[
                        Alignment.topLeft,
                        Alignment.topRight,
                        Alignment.bottomLeft,
                        Alignment.bottomRight,
                      ])
                        Align(
                          alignment: corner,
                          child: const SizedBox.square(
                            dimension: 3,
                            child: ColoredBox(color: marker),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Future<List<Color>> corners() async {
        final RenderRepaintBoundary render = tester.renderObject(
          find.byKey(boundary),
        );
        return (await tester.runAsync(() async {
          final ui.Image image = await render.toImage();
          final ByteData data = (await image.toByteData())!;
          image.dispose();
          return <Color>[
            for (final (int x, int y) in <(int, int)>[
              (1, 1),
              (198, 1),
              (1, 198),
              (198, 198),
            ])
              Color.fromARGB(
                data.getUint8((y * 200 + x) * 4 + 3),
                data.getUint8((y * 200 + x) * 4),
                data.getUint8((y * 200 + x) * 4 + 1),
                data.getUint8((y * 200 + x) * 4 + 2),
              ),
          ];
        }))!;
      }

      expect(await corners(), everyElement(marker));
      fakePlatform.emitWindowFocusChanged(false);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      for (final Color color in await corners()) {
        // A 3 px marker spread over a 30 px blur is close to plain white.
        expect(color.r - color.g, lessThan(0.1));
      }
    });

    test('a blur too weak to hide content is rejected', () async {
      for (final double sigma in <double>[0, 14.9, double.nan]) {
        await expectLater(
          defender.init(
            protectionStyle: FlutterDefenderProtectionStyle.blur,
            blurSigma: sigma,
          ),
          throwsArgumentError,
        );
      }
    });

    testWidgets('a failed refresh clears the previous iOS copy', (
      WidgetTester tester,
    ) async {
      Future<ui.Image> image() async {
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(Colors.red, BlendMode.src);
        return recorder.endRecording().toImage(2, 2);
      }

      final List<int?> sent = <int?>[];
      bool failSend = false;
      Future<ui.Image?> Function() capture = image;
      final CaptureBackdropController controller = CaptureBackdropController(
        (Uint8List? rgba, int width, int height) async {
          if (failSend && rgba != null) {
            throw PlatformException(code: 'send_failure');
          }
          sent.add(rgba?.length);
        },
        capture: () => capture(),
      );
      Future<void> refresh() async {
        tester.binding.scheduleFrame();
        await tester.pump();
        await tester.pump(CaptureBackdropController.interval);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }

      controller.start(blurSigma: 30);
      await refresh();
      expect(sent.last, 16);

      for (final void Function() breakRefresh in <void Function()>[
        () => capture = () async => null,
        () => capture = () async => throw StateError('capture failed'),
        () => failSend = true,
      ]) {
        breakRefresh();
        await refresh();
        expect(sent.last, isNull);

        capture = image;
        failSend = false;
        await refresh();
        expect(sent.last, 16);
      }

      // A refresh that fails after stop must not send anything more.
      final Completer<ui.Image?> pending = Completer<ui.Image?>();
      capture = () => pending.future;
      await refresh();
      controller.stop();
      await tester.pump();
      final int calls = sent.length;
      pending.complete(null);
      await tester.pump();
      expect(sent.last, isNull);
      expect(sent.length, calls);
    });

    testWidgets('iOS gets a blurred copy only while a guard is active', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await defender.init(
          protectionStyle: FlutterDefenderProtectionStyle.blur,
        );
        await pumpGuard(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        // The copy is taken from a timer, so advance the clock before letting
        // the engine finish the image.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();

        expect(fakePlatform.backdropCalls, isNotEmpty);
        final (int? bytes, int width, int height) =
            fakePlatform.backdropCalls.last;
        expect((width, height), (100, 75));
        expect(bytes, width * height * 4);

        await tester.pumpWidget(const MaterialApp(home: Text('open')));
        await tester.pumpAndSettle();
        expect(fakePlatform.backdropCalls.last, (null, 0, 0));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('no copy is taken on Android or with the solid style', (
      WidgetTester tester,
    ) async {
      Future<void> settle() async {
        await pumpGuard(tester);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }

      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await defender.init(
          protectionStyle: FlutterDefenderProtectionStyle.blur,
        );
        await settle();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        await defender.init();
        await settle();
        expect(fakePlatform.backdropCalls, isEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
