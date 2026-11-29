/// Golden cho màn Ôn luyện (800x360): chọn nhóm, đang làm câu có hình,
/// kết quả. Cùng cơ chế với `town_golden_test.dart`: phông DejaVu thay
/// Nunito, ảnh kỳ vọng nhúng base64 trong `goldens/practice_golden_data.dart`.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/database/database_provider.dart';
import 'package:timokid/core/theme/app_theme.dart';
import 'package:timokid/core/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:timokid/core/time/clock.dart';
import 'package:timokid/features/practice/practice_content.dart';
import 'package:timokid/features/practice/practice_screen.dart';

import '../../goldens/practice_golden_data.dart';

void _restoreGoldens() {
  const goldens = {
    'test/goldens/practice_home_800x360.png': practiceHomeBase64,
    'test/goldens/practice_round_800x360.png': practiceRoundBase64,
    'test/goldens/practice_result_800x360.png': practiceResultBase64,
  };
  for (final entry in goldens.entries) {
    File(entry.key).writeAsBytesSync(base64Decode(entry.value));
  }
}

Future<void> _loadTestFonts() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Nunito')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
  final exe = File(Platform.resolvedExecutable);
  final icons = File(
    '${exe.parent.parent.parent.parent.path}/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (await icons.exists()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await l.load();
  }
}

void main() {
  setUpAll(() async {
    await _loadTestFonts();
    _restoreGoldens();
  });

  testWidgets('Ôn luyện: chọn nhóm, làm bài, kết quả (800x360)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(
      executor: NativeDatabase.memory(),
      clock: const SystemClock(),
    );
    addTearDown(db.close);
    final bank = PracticeBank.fromJsonString(
      File(PracticeConfig.contentAsset).readAsStringSync(),
    );
    final router = GoRouter(
      initialLocation: PracticeScreen.route,
      routes: [
        GoRoute(
          path: PracticeScreen.route,
          builder: (context, state) => const PracticeScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          practiceBankProvider.overrideWith((ref) => bank),
          practiceRandomProvider.overrideWithValue(Random(7)),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../goldens/practice_home_800x360.png'),
    );

    await tester.tap(find.byKey(const Key('practice-card-geo')));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byKey(const Key('practice-screen')));
    await tester.runAsync(() async {
      for (final i in bank.ofPart(PracticePart.geo)) {
        await precacheImage(AssetImage(i.image), ctx);
      }
    });
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../goldens/practice_round_800x360.png'),
    );

    await tester.tap(find.byKey(const Key('practice-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('practice-submit-confirm')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../goldens/practice_result_800x360.png'),
    );
  });
}
