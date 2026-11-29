/// Widget test cho màn Ôn luyện: chọn nhóm, làm vòng, hộp thoại nộp bài,
/// kết quả ✓/✗ (không lộ đáp án), Ôn tiếp / Thoát.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/database/app_database.dart';
import 'package:timokid/core/database/database_provider.dart';
import 'package:timokid/core/time/clock.dart';
import 'package:timokid/features/practice/practice_content.dart';
import 'package:timokid/features/practice/practice_screen.dart';
import 'package:timokid/features/town/town_screen.dart';

const int _seed = 7;

void main() {
  late AppDatabase db;
  late PracticeBank bank;

  setUp(() {
    db = AppDatabase(
      executor: NativeDatabase.memory(),
      clock: const SystemClock(),
    );
    addTearDown(db.close);
    bank = PracticeBank.fromJsonString(
      File(PracticeConfig.contentAsset).readAsStringSync(),
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(800, 360),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: PracticeScreen.route,
      routes: [
        GoRoute(
          path: PracticeScreen.route,
          builder: (context, state) => const PracticeScreen(),
        ),
        GoRoute(
          path: TownScreen.route,
          builder: (context, state) => const Scaffold(key: Key('town-stub')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          practiceBankProvider.overrideWith((ref) => bank),
          practiceRandomProvider.overrideWithValue(Random(_seed)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Câu hỏi của vòng đầu tiên (cùng hạt giống nên giống hệt màn hình).
  List<PracticeItem> firstRound(PracticeGroup g) => bank.draw(g, Random(_seed));

  /// Trả lời câu đang hiện. Trả về chuỗi hiển thị "Bạn trả lời" khi sai.
  Future<void> answer(
    WidgetTester tester,
    PracticeItem item, {
    required bool correct,
  }) async {
    switch (item.type) {
      case PracticeType.number:
        final n = int.parse(item.answer);
        await tester.enterText(
          find.byKey(const Key('practice-answer-field')),
          '${correct ? n : n + 1}',
        );
      case PracticeType.letter:
        await tester.enterText(
          find.byKey(const Key('practice-answer-field')),
          correct
              ? item.answer.toLowerCase()
              : (item.answer == 'A' ? 'B' : 'A'),
        );
      case PracticeType.choice:
        final k = item.options.indexWhere(
          (o) => correct ? o == item.answer : o != item.answer,
        );
        await tester.tap(find.byKey(Key('practice-option-$k')));
      case PracticeType.signs:
        final taps = correct
            ? [for (final c in item.answer.split('')) c == '+' ? 1 : 2]
            : [1, 1, 1];
        for (var k = 0; k < 3; k++) {
          for (var t = 0; t < taps[k]; t++) {
            await tester.tap(find.byKey(Key('practice-sign-$k')));
            await tester.pump();
          }
        }
    }
    await tester.pump();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('practice-next')));
    await tester.pumpAndSettle();
  }

  testWidgets('màn chọn nhóm: tiêu đề, 5 phần + Giống đề thi', (tester) async {
    await pump(tester);
    expect(find.text('Ôn luyện TIMO'), findsOneWidget);
    expect(find.text('Đề TIMO 2 – Vòng Quốc gia 2026'), findsOneWidget);
    for (final g in PracticeGroup.all) {
      expect(find.byKey(Key('practice-card-${g.code}')), findsOneWidget);
      expect(find.text(g.title), findsOneWidget);
    }
    for (final p in PracticePart.values) {
      expect(find.textContaining(p.english), findsOneWidget);
    }
  });

  testWidgets('làm vòng theo phần: 5 câu, trả lời, chuyển câu, chip tô màu', (
    tester,
  ) async {
    await pump(tester);
    final items = firstRound(PracticeGroup.part(PracticePart.arith));
    await tester.tap(find.byKey(const Key('practice-card-arith')));
    await tester.pumpAndSettle();

    expect(find.text('Câu 1/5'), findsOneWidget);
    expect(find.byKey(const Key('practice-question-image')), findsOneWidget);
    expect(find.byKey(const Key('practice-prev')), findsOneWidget);
    // Không giờ, không phản hồi đúng/sai, không đáp án.
    expect(find.textContaining('Đáp án'), findsNothing);
    expect(find.textContaining('Gợi ý'), findsNothing);

    Color? chipColor(int i) {
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byKey(Key('practice-chip-$i')),
          matching: find.byType(Container),
        ),
      );
      return (box.decoration as BoxDecoration).color;
    }

    expect(chipColor(0), Colors.white);
    await answer(tester, items[0], correct: true);
    expect(chipColor(0), isNot(Colors.white));
    await next(tester);
    expect(find.text('Câu 2/5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-prev')));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-chip-3')));
    await tester.pumpAndSettle();
    expect(find.text('Câu 4/5'), findsOneWidget);
  });

  testWidgets('nộp thiếu bài: hộp thoại "Còn X câu chưa làm", Làm tiếp ở lại', (
    tester,
  ) async {
    await pump(tester);
    final items = firstRound(PracticeGroup.part(PracticePart.logic));
    await tester.tap(find.byKey(const Key('practice-card-logic')));
    await tester.pumpAndSettle();
    await answer(tester, items[0], correct: true);

    await tester.tap(find.byKey(const Key('practice-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Còn 4 câu chưa làm. Nộp bài?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-submit-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('practice-submit-dialog')), findsNothing);
    expect(find.text('Câu 1/5'), findsOneWidget);
    expect(find.byKey(const Key('practice-score')), findsNothing);
  });

  testWidgets('kết quả: điểm, ✓/✗, không lộ đáp án; Ôn tiếp và Thoát', (
    tester,
  ) async {
    await pump(tester);
    final items = firstRound(PracticeGroup.part(PracticePart.number));
    await tester.tap(find.byKey(const Key('practice-card-number')));
    await tester.pumpAndSettle();

    // Câu 1 đúng, câu 2 sai, câu 3 đúng, câu 4-5 bỏ trống.
    await answer(tester, items[0], correct: true);
    await next(tester);
    await answer(tester, items[1], correct: false);
    await next(tester);
    await answer(tester, items[2], correct: true);

    await tester.tap(find.byKey(const Key('practice-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Còn 2 câu chưa làm. Nộp bài?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-submit-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('8/20 điểm'), findsOneWidget);
    expect(find.text('Đúng 2/5 câu'), findsOneWidget);
    expect(find.text('1 ✓'), findsOneWidget);
    expect(find.text('2 ✗'), findsOneWidget);
    expect(find.text('3 ✓'), findsOneWidget);
    expect(find.text('4 ✗'), findsOneWidget);
    expect(find.text('5 ✗'), findsOneWidget);
    expect(find.textContaining('Đáp án'), findsNothing);

    // Chạm câu sai: thấy ảnh đề + câu trả lời của bạn, không có đáp án đúng.
    await tester.tap(find.byKey(const Key('practice-result-chip-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('practice-review-dialog')), findsOneWidget);
    expect(find.byKey(const Key('practice-question-image')), findsOneWidget);
    final shown = tester.widget<Text>(
      find.byKey(const Key('practice-review-answer')),
    );
    expect(shown.data, startsWith('Bạn trả lời: '));
    expect(shown.data, isNot(contains('Đáp án')));
    if (items[1].type == PracticeType.number) {
      expect(shown.data, 'Bạn trả lời: ${int.parse(items[1].answer) + 1}');
    }
    // Câu bỏ trống.
    await tester.tapAt(const Offset(2, 2)); // đóng hộp thoại
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('practice-result-chip-3')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa trả lời câu này'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();

    // Lịch sử lưu cục bộ.
    final raw = await db.settingsDao.getValue(key: PracticeConfig.historyKey);
    final hist = jsonDecode(raw!) as List;
    expect(hist, hasLength(1));
    expect(hist.single['group'], 'number');
    expect(hist.single['correct'], 2);
    expect(hist.single['total'], 5);

    // Ôn tiếp → về chọn nhóm, vòng mới.
    await tester.tap(find.byKey(const Key('practice-again')));
    await tester.pumpAndSettle();
    expect(find.text('Ôn luyện TIMO'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-card-geo')));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/5'), findsOneWidget);
  });

  testWidgets('Thoát từ kết quả về Thị trấn', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('practice-card-comb')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('practice-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('practice-submit-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('0/20 điểm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('practice-exit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('town-stub')), findsOneWidget);
  });

  testWidgets('Giống đề thi: 25 câu, trả lời đủ 4 dạng, điểm tối đa 100', (
    tester,
  ) async {
    await pump(tester);
    final items = firstRound(PracticeGroup.exam);
    await tester.tap(find.byKey(const Key('practice-card-exam')));
    await tester.pumpAndSettle();
    expect(find.text('Câu 1/25'), findsOneWidget);
    for (var i = 0; i < 25; i++) {
      await answer(tester, items[i], correct: true);
      if (i < 24) await next(tester);
    }
    // Đủ bài: nộp thẳng, không hỏi.
    await tester.tap(find.byKey(const Key('practice-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('practice-submit-dialog')), findsNothing);
    expect(find.text('100/100 điểm'), findsOneWidget);
    expect(find.text('Đúng 25/25 câu'), findsOneWidget);
  });

  for (final size in const [Size(608, 248), Size(800, 360)]) {
    testWidgets('không tràn ${size.width.toInt()}x${size.height.toInt()}', (
      tester,
    ) async {
      await pump(tester, size: size);
      expect(tester.takeException(), isNull);
      // Chọn câu dạng "signs" và "choice" (bố cục ô trả lời dài nhất).
      await tester.tap(find.byKey(const Key('practice-card-exam')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final items = firstRound(PracticeGroup.exam);
      for (var i = 0; i < 25; i++) {
        await next(tester).catchError((_) {});
        expect(tester.takeException(), isNull, reason: 'câu ${i + 1}');
        if (i == 24) break;
      }
      expect(items, hasLength(25));
      await tester.tap(find.byKey(const Key('practice-submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('practice-submit-confirm')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('practice-result-chip-0')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
