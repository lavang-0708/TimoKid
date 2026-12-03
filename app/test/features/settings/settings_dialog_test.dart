/// Hộp Cài đặt (bánh răng ở HUD Phòng/Thị trấn): thẻ tài khoản, đăng xuất
/// về màn đăng nhập, đăng nhập lại khi phiên hết hạn, hai công tắc âm
/// thanh/nhạc lưu vào settings. Không có cổng phụ huynh.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/features/auth/login_screen.dart';
import 'package:timokid/features/settings/settings_dialog.dart';
import 'package:timokid/features/room/room_screen.dart';
import 'package:timokid/features/town/town_screen.dart';

import '../../helpers/sync_harness.dart';

void main() {
  late SyncHarness h;

  setUp(() async {
    h = SyncHarness();
    await h.db.ensureSeeded();
  });

  GoRouter router(String start) => GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: RoomScreen.route,
        builder: (context, state) => const RoomScreen(),
      ),
      GoRoute(
        path: TownScreen.route,
        builder: (context, state) => const TownScreen(),
      ),
      GoRoute(
        path: LoginScreen.route,
        builder: (context, state) => const LoginScreen(),
      ),
    ],
  );

  Future<void> openSettings(WidgetTester tester) async {
    final button = find.byKey(const Key('settings-button'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-dialog')), findsOneWidget);
    // Không có câu hỏi cổng phụ huynh chắn trước.
    expect(find.byKey(const Key('parent-gate')), findsNothing);
  }

  for (final start in [RoomScreen.route, TownScreen.route]) {
    testWidgets('$start: bánh răng, thứ tự thẻ tài khoản / âm thanh / nhạc', (
      tester,
    ) async {
      h.signIn();
      final c = await h.pump(tester, router(start));
      await c.read(authProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sound-settings-button')), findsNothing);
      expect(find.byTooltip('Cài đặt'), findsOneWidget);
      await openSettings(tester);
      expect(
        find.descendant(
          of: find.byType(SettingsDialog),
          matching: find.text('Cài đặt'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Tài khoản: bo@example.com'), findsOneWidget);
      expect(find.byKey(const Key('settings-logout')), findsOneWidget);
      double top(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      expect(top('settings-account-card'), lessThan(top('toggle-sfx')));
      expect(top('toggle-sfx'), lessThan(top('toggle-music')));
    });

    testWidgets('$start: công tắc lưu vào settings', (tester) async {
      await h.pump(tester, router(start));
      await openSettings(tester);

      Switch sw(String key) => tester.widget<Switch>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(Switch),
        ),
      );
      expect(sw('toggle-sfx').value, isTrue);
      expect(sw('toggle-music').value, isTrue);

      await tester.tap(find.byKey(const Key('toggle-sfx')));
      await tester.pumpAndSettle();
      expect(await h.db.settingsDao.getValue(key: 'sound_enabled'), 'false');
      expect(await h.db.settingsDao.getValue(key: 'music_enabled'), 'true');

      await tester.tap(find.byKey(const Key('toggle-music')));
      await tester.pumpAndSettle();
      expect(await h.db.settingsDao.getValue(key: 'music_enabled'), 'false');

      // Đóng bằng nút X rồi mở lại: giữ trạng thái đã lưu.
      await tester.tap(find.byKey(const Key('settings-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-dialog')), findsNothing);
      await openSettings(tester);
      expect(sw('toggle-sfx').value, isFalse);
      expect(sw('toggle-music').value, isFalse);
    });
  }

  testWidgets('đăng xuất: hỏi xác nhận, rồi về màn đăng nhập', (tester) async {
    h.signIn();
    final c = await h.pump(tester, router(TownScreen.route));
    await c.read(authProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await openSettings(tester);
    await tester.tap(find.byKey(const Key('settings-logout')));
    await tester.pumpAndSettle();
    expect(find.textContaining('lưu lên máy chủ trước khi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-logout-cancel')));
    await tester.pumpAndSettle();
    expect(c.read(authProvider).signedIn, isTrue);

    await tester.tap(find.byKey(const Key('settings-logout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-logout-confirm')));
    await tester.pumpAndSettle();
    expect(c.read(authProvider).signedIn, isFalse);
    expect(h.store.data, isEmpty);
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
    expect(find.byKey(const Key('settings-dialog')), findsNothing);
    expect(await h.db.childrenDao.getFirstChild(), isNotNull);
  });

  testWidgets('phiên hết hạn: hiện "Đăng nhập lại" thay cho Đăng xuất', (
    tester,
  ) async {
    h.signIn();
    h.neon.sessionExpired = true;
    final c = await h.pump(tester, router(RoomScreen.route));
    await c.read(authProvider.notifier).refresh();
    await c.read(syncControllerProvider.notifier).syncNow();
    await tester.pumpAndSettle();
    await openSettings(tester);
    expect(find.byKey(const Key('settings-logout')), findsNothing);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-relogin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });

  for (final size in [const Size(608, 248), const Size(800, 360)]) {
    testWidgets('không tràn ở ${size.width}x${size.height}', (tester) async {
      h.signIn();
      final c = await h.pump(tester, router(RoomScreen.route), size: size);
      await c.read(authProvider.notifier).refresh();
      await tester.pumpAndSettle();
      // Ở 608x248 hàng nút dưới của Phòng đè lên bánh răng (có từ trước,
      // nút loa cũ cũng vậy) nên mở hộp bằng hàm, chỉ kiểm không tràn.
      unawaited(showSettingsDialog(tester.element(find.byType(RoomScreen))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-dialog')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
