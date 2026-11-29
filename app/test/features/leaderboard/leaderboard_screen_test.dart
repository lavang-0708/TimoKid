import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/core/theme/app_theme.dart';
import 'package:timokid/features/leaderboard/hall_of_fame_config.dart';
import 'package:timokid/features/leaderboard/leaderboard_screen.dart';

import 'leaderboard_fake.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeLeaderboardApi api, {
    Size size = const Size(800, 360),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: LeaderboardScreen.route,
      routes: [
        GoRoute(
          path: LeaderboardScreen.route,
          builder: (context, state) => const LeaderboardScreen(),
        ),
        GoRoute(
          path: '/town',
          builder: (context, state) => const Scaffold(key: Key('town-stub')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(api.client),
          sessionStoreProvider.overrideWithValue(api.store),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  final rows = [
    lbRow(1, 'Mít', floors: 12, stars: 340, arena: 80),
    lbRow(2, 'Na', floors: 10, stars: 300, arena: 70),
    lbRow(3, 'Bơ', floors: 9, stars: 1234, arena: 60),
    lbRow(4, 'Ổi', floors: 8, stars: 20),
    lbRow(5, 'Táo', floors: 7, stars: 10, me: true),
  ];

  testWidgets('bục top 3, danh sách từ hạng 4 và dòng Bạn được ghim', (
    tester,
  ) async {
    final api = FakeLeaderboardApi(rows)..signIn();
    await pump(tester, api);

    expect(find.text('Bảng vinh danh'), findsOneWidget);
    for (final t in ['Thành tích', 'Đấu trường', 'Xu', 'Kim cương']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(api.calls.single['p_board'], 'achievement');
    expect(api.calls.single['p_period'], 'week');

    for (final i in [1, 2, 3]) {
      expect(find.byKey(Key('lb-podium-$i')), findsOneWidget);
    }
    expect(find.text('9 tầng · 1.234 sao'), findsOneWidget);
    expect(find.byKey(const Key('lb-row-0')), findsOneWidget);
    expect(find.text('Ổi'), findsOneWidget);
    expect(find.text('Táo'), findsOneWidget);
    // Dòng ghim: "Bạn" + hạng + giá trị của chính người chơi.
    expect(
      find.descendant(
        of: find.byKey(const Key('lb-me-row')),
        matching: find.text('Bạn'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('lb-me-row')),
        matching: find.text('7 tầng · 10 sao'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('đổi tab và kỳ thì gọi lại đúng bảng', (tester) async {
    final api = FakeLeaderboardApi(rows)
      ..signIn()
      ..byKey = {
        'xu/all': [lbRow(1, 'Mít', xu: 12345)],
      };
    await pump(tester, api);

    await tester.tap(find.byKey(const Key('lb-tab-xu')));
    await tester.pumpAndSettle();
    expect(api.calls.last['p_board'], 'xu');
    expect(api.calls.last['p_period'], 'week');

    await tester.tap(find.byKey(const Key('lb-period-all')));
    await tester.pumpAndSettle();
    expect(api.calls.last['p_board'], 'xu');
    expect(api.calls.last['p_period'], 'all');
    expect(find.text('12.345 xu'), findsOneWidget);
    expect(find.text('Chưa có hạng – chơi thêm nhé!'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lb-tab-arena')));
    await tester.pumpAndSettle();
    expect(find.text('80 điểm'), findsWidgets);
    await tester.tap(find.byKey(const Key('lb-tab-gem')));
    await tester.pumpAndSettle();
    expect(find.text('0 kim cương'), findsWidgets);
  });

  testWidgets('bảng trống', (tester) async {
    final api = FakeLeaderboardApi([])..signIn();
    await pump(tester, api);
    expect(find.byKey(const Key('lb-empty')), findsOneWidget);
    expect(find.textContaining('Chưa có ai'), findsOneWidget);
  });

  testWidgets('mất mạng: thông báo thân thiện, thử lại được', (tester) async {
    final api = FakeLeaderboardApi(rows)
      ..signIn()
      ..offline = true;
    await pump(tester, api);
    expect(find.text('Cần kết nối mạng để xem Bảng vinh danh'), findsOneWidget);

    api.offline = false;
    await tester.tap(find.byKey(const Key('lb-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lb-podium-1')), findsOneWidget);
  });

  testWidgets('chưa đăng nhập: nhắc đăng nhập lại', (tester) async {
    final api = FakeLeaderboardApi(rows);
    await pump(tester, api);
    expect(find.textContaining('Hãy đăng nhập lại'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('ít hơn 3 người và màn nhỏ 608x248 không tràn', (tester) async {
    final api = FakeLeaderboardApi([lbRow(1, 'Mít', floors: 1, stars: 2)])
      ..signIn();
    await pump(tester, api, size: const Size(608, 248));
    expect(find.byKey(const Key('lb-podium-1')), findsOneWidget);
    expect(find.byKey(const Key('lb-podium-2')), findsNothing);
    expect(tester.takeException(), isNull);

    api.rows = rows;
    await tester.tap(find.byKey(const Key('lb-tab-arena')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('icon Vinh danh và ảnh Đài vinh danh có file, đúng đường dẫn', () {
    expect(leaderboardIconAsset, 'assets/images/ui/ui_icon_leaderboard.webp');
    for (final a in [
      leaderboardIconAsset,
      hallOfFameBackgroundAsset,
      hallOfFameBuildingAsset,
    ]) {
      expect(File(a).existsSync(), isTrue, reason: a);
    }
  });

  testWidgets('màn Bảng vinh danh hiện ảnh nền hall_of_fame_bg', (
    tester,
  ) async {
    final api = FakeLeaderboardApi(rows)..signIn();
    await pump(tester, api);
    expect(hallOfFameScreenArtReady, isTrue);
    final img = tester.widget<Image>(find.byKey(const Key('leaderboard-bg')));
    expect((img.image as AssetImage).assetName, hallOfFameBackgroundAsset);
    expect(img.fit, BoxFit.cover);
    expect(find.byKey(const Key('lb-podium-1')), findsOneWidget);
  });
}
