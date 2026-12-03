/// Đăng nhập ghi dấu máy; máy bị chiếm tự đăng xuất về màn đăng nhập kèm
/// thông báo; ra nền thì gửi dữ liệu; mở app nguội vào Thị trấn.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/database/database_provider.dart';
import 'package:timokid/core/router/app_router.dart';
import 'package:timokid/core/sync/active_device.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/core/theme/app_theme.dart';

import '../../helpers/restore_fixture.dart';
import '../../helpers/sync_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SyncHarness h;

  setUp(() async {
    h = SyncHarness();
    await h.db.ensureSeeded();
  });

  /// Như `SyncHarness.pump` nhưng có `SyncHost` (nghe ra nền / bị chiếm).
  Future<ProviderContainer> pumpApp(
    WidgetTester tester,
    GoRouter router,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(h.db.close);
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(h.db),
        httpClientProvider.overrideWithValue(h.neon.client),
        sessionStoreProvider.overrideWithValue(h.store),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
          builder: (context, child) =>
              SyncHost(router: router, child: child ?? const SizedBox()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  Map<String, Object?>? marker() {
    for (final r in h.neon.table('settings').values) {
      if (r['key'] == activeDeviceKey && r['child_id'] == null) return r;
    }
    return null;
  }

  testWidgets('đăng nhập ghi dấu máy lên server', (tester) async {
    await pumpApp(tester, AppRouter.create(showLogin: true));
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'bo@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'matkhau123',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(marker(), isNotNull);
    expect(
      (marker()!['value'] as Map)['device_id'],
      await ActiveDevice(
        db: h.db,
        client: h.neon.signedInClient(h.store),
      ).deviceId(),
    );
  });

  testWidgets(
    'máy khác đăng nhập: tự đăng xuất, về màn đăng nhập + thông báo',
    (tester) async {
      h.signIn();
      await seedChildData(h.db, attempts: 2);
      final c = await pumpApp(tester, AppRouter.create(startInTown: true));
      await c.read(authProvider.notifier).refresh();
      // máy này đăng nhập trước, máy B sau
      await ActiveDevice(
        db: h.db,
        client: h.neon.signedInClient(h.store),
      ).markLogin();
      h.neon
          .table('settings')
          .removeWhere((_, r) => r['key'] == activeDeviceKey);
      h.neon.table('settings')['am'] = {
        'id': 'am',
        'child_id': null,
        'key': activeDeviceKey,
        'value': {
          'device_id': 'dev-B',
          'at': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 1))
              .toIso8601String(),
        },
        'created_at': '2026-12-04T10:00:00+00:00',
        'updated_at': '2026-12-04T10:00:00+00:00',
      };
      await c.read(syncControllerProvider.notifier).syncNow();
      await tester.pumpAndSettle();
      expect(c.read(authProvider).signedIn, isFalse);
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
      expect(
        find.text('Tài khoản đã đăng nhập trên máy khác.'),
        findsOneWidget,
      );
      expect(h.neon.table('attempts').length, 2); // đã gửi nốt trước khi thoát
      expect(h.store.data, isEmpty);
    },
  );

  testWidgets('dấu của chính máy này: vẫn đăng nhập', (tester) async {
    h.signIn();
    final c = await pumpApp(tester, AppRouter.create(startInTown: true));
    await c.read(authProvider.notifier).refresh();
    await ActiveDevice(
      db: h.db,
      client: h.neon.signedInClient(h.store),
    ).markLogin();
    await c.read(syncControllerProvider.notifier).syncNow();
    await tester.pumpAndSettle();
    expect(c.read(authProvider).signedIn, isTrue);
    expect(find.byKey(const Key('town-screen')), findsOneWidget);
  });

  testWidgets('ra nền (paused) thì gửi dữ liệu chờ lên server', (tester) async {
    h.signIn();
    final c = await pumpApp(tester, AppRouter.create(startInTown: true));
    await c.read(authProvider.notifier).refresh();
    await seedChildData(h.db, attempts: 3);
    expect(h.neon.table('attempts'), isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(h.neon.table('attempts').length, 3);
  });

  testWidgets('mở app nguội (đã đăng nhập, đã mở đầu) vào Thị trấn', (
    tester,
  ) async {
    h.signIn();
    await seedChildData(h.db, attempts: 1); // đã xong mở đầu
    await pumpApp(tester, AppRouter.create(startInTown: true));
    expect(find.byKey(const Key('town-screen')), findsOneWidget);
    expect(find.byKey(const Key('room-screen')), findsNothing);
  });
}
