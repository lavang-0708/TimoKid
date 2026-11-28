/// Golden test Bảng vinh danh ở 800x360 (nền kem, chưa có hình Đài vinh danh).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/sync/sync_providers.dart';
import 'package:timokid/core/theme/app_theme.dart';
import 'package:timokid/features/leaderboard/leaderboard_screen.dart';

import '../../goldens/leaderboard_golden_data.dart';
import '../../helpers/ui_images.dart';
import 'leaderboard_fake.dart';

Future<void> _loadTestFonts() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Nunito')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

void main() {
  setUpAll(() async {
    await _loadTestFonts();
    File('test/goldens/leaderboard_800x360.png')
        .writeAsBytesSync(base64Decode(leaderboardBase64));
  });

  testWidgets('Bảng vinh danh 800x360', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeLeaderboardApi([
      lbRow(1, 'Mít', floors: 12, stars: 340),
      lbRow(2, 'Na', floors: 10, stars: 300),
      lbRow(3, 'Bơ', floors: 9, stars: 1234),
      lbRow(4, 'Ổi', floors: 8, stars: 20),
      lbRow(5, 'Táo', floors: 7, stars: 10),
      lbRow(6, 'Dưa', floors: 5, stars: 99),
      lbRow(9, 'Bé Na', me: true, floors: 3, stars: 12),
    ])..signIn();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const LeaderboardScreen(),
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
    await precacheUiImages(tester);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LeaderboardScreen),
      matchesGoldenFile('../../goldens/leaderboard_800x360.png'),
    );
  });
}
