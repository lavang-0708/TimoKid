/// Test thuần Dart cho nội dung, chấm điểm và bốc câu của Ôn luyện.
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:timokid/features/practice/practice_content.dart';

PracticeBank loadBank() => PracticeBank.fromJsonString(
  File(PracticeConfig.contentAsset).readAsStringSync(),
);

PracticeItem byType(PracticeBank b, PracticeType t) =>
    b.items.firstWhere((i) => i.type == t);

void main() {
  final bank = loadBank();

  test('JSON có 75 câu, 15 câu mỗi phần, 4 điểm một câu', () {
    expect(bank.items, hasLength(75));
    expect({for (final i in bank.items) i.id}, hasLength(75));
    for (final p in PracticePart.values) {
      expect(bank.ofPart(p), hasLength(15), reason: p.name);
    }
    expect(bank.pointsPerQuestion, 4);
  });

  test('mọi ảnh câu hỏi tồn tại; dạng signs có 4 số + vế phải', () {
    for (final i in bank.items) {
      expect(File(i.image).existsSync(), isTrue, reason: i.image);
      if (i.type == PracticeType.signs) {
        expect(i.numbers, hasLength(4));
        expect(i.answer, hasLength(3));
        expect(i.result, isNotEmpty);
      }
      if (i.type == PracticeType.choice) {
        expect(i.options, contains(i.answer));
      }
    }
  });

  test('chấm số: đúng số nguyên, bỏ trống/sai là sai', () {
    final i = byType(bank, PracticeType.number);
    final n = int.parse(i.answer);
    expect(i.isCorrect('$n'), isTrue);
    expect(i.isCorrect(' $n '), isTrue);
    expect(i.isCorrect('${n + 1}'), isFalse);
    expect(i.isCorrect(''), isFalse);
    expect(i.isCorrect(null), isFalse);
    expect(i.isCorrect('abc'), isFalse);
  });

  test('chấm chữ cái: không phân biệt hoa thường', () {
    final i = byType(bank, PracticeType.letter);
    expect(i.isCorrect(i.answer), isTrue);
    expect(i.isCorrect(i.answer.toLowerCase()), isTrue);
    expect(i.isCorrect(i.answer == 'A' ? 'B' : 'A'), isFalse);
    expect(i.isCorrect(''), isFalse);
  });

  test('chấm lựa chọn: đúng nguyên văn lựa chọn', () {
    final i = byType(bank, PracticeType.choice);
    expect(i.isCorrect(i.answer), isTrue);
    final other = i.options.firstWhere((o) => o != i.answer);
    expect(i.isCorrect(other), isFalse);
    expect(i.isCorrect(null), isFalse);
  });

  test('chấm dấu: cả 3 dấu phải khớp, thiếu một dấu là sai', () {
    final i = byType(bank, PracticeType.signs);
    expect(i.answer, '+-+');
    expect(i.isCorrect('+-+'), isTrue);
    expect(i.isCorrect('+-'), isFalse);
    expect(i.isCorrect('+- '), isFalse);
    expect(i.isCorrect('+++'), isFalse);
    expect(i.isCorrect('   '), isFalse);
  });

  test('bốc theo phần: 5 câu khác nhau, cùng phần đó', () {
    for (final p in PracticePart.values) {
      for (var seed = 0; seed < 20; seed++) {
        final items = bank.draw(PracticeGroup.part(p), Random(seed));
        expect(items, hasLength(5));
        expect({for (final i in items) i.id}, hasLength(5));
        expect(items.every((i) => i.part == p), isTrue);
      }
    }
  });

  test('bốc giống đề thi: 25 câu, 5 câu mỗi phần theo thứ tự phần', () {
    final items = bank.draw(PracticeGroup.exam, Random(3));
    expect(items, hasLength(25));
    expect({for (final i in items) i.id}, hasLength(25));
    for (var k = 0; k < 25; k++) {
      expect(items[k].part, PracticePart.values[k ~/ 5]);
    }
  });

  test('mỗi vòng bốc lại: các vòng liên tiếp có thể khác nhau', () {
    final rng = Random(5);
    final a = bank.draw(PracticeGroup.exam, rng).map((i) => i.id).toList();
    final b = bank.draw(PracticeGroup.exam, rng).map((i) => i.id).toList();
    expect(a, isNot(b));
  });

  test('kết quả vòng: điểm = số đúng x 4, lịch sử có đủ trường', () {
    final items = bank.draw(PracticeGroup.part(PracticePart.arith), Random(1));
    final answers = {
      for (final i in items.take(3)) i.id: i.answer,
      // Câu thứ 4 trả lời sai (đáp án rác), câu 5 bỏ trống.
      items[3].id: items[3].type == PracticeType.signs ? '   ' : '!!',
    };
    final r = PracticeResult(
      group: PracticeGroup.part(PracticePart.arith),
      items: items,
      answers: answers,
      pointsPerQuestion: 4,
    );
    expect(r.correctCount, 3);
    expect(r.points, 12);
    expect(r.maxPoints, 20);
    final h = r.toHistoryJson(DateTime(2026, 11, 29));
    expect(h['group'], 'arith');
    expect(h['correct'], 3);
    expect(h['total'], 5);
    expect(h['points'], 12);
  });
}
