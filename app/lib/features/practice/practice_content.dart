/// Ôn luyện — nội dung đề thật (TIMO 2 Vòng Quốc gia 2026, đề số 3, 7, 13),
/// chấm điểm và bốc câu hỏi. Tách khỏi giao diện để test thuần Dart.
///
/// Điểm ôn luyện tách hẳn khỏi kinh tế game: không xu, không kim cương.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PracticeConfig {
  PracticeConfig._();

  static const String contentAsset =
      'assets/content/practice_timo2_national_2026.json';

  /// Số câu mỗi phần trong một vòng (cả vòng theo phần và "Giống đề thi").
  static const int perPart = 5;

  /// Khóa lưu lịch sử vòng ôn trong bảng `settings` (cài đặt chung).
  static const String historyKey = 'practice_history';
  static const int historyLimit = 100;
}

/// 5 phần của đề, theo đúng thứ tự trong đề thi.
enum PracticePart {
  logic('Tư duy logic', 'Logical Thinking'),
  arith('Số học', 'Arithmetic'),
  number('Lý thuyết số', 'Number Theory'),
  geo('Hình học', 'Geometry'),
  comb('Tổ hợp', 'Combinatorics');

  const PracticePart(this.title, this.english);
  final String title;
  final String english;

  static PracticePart fromCode(String code) =>
      PracticePart.values.firstWhere((p) => p.name == code);
}

/// Nhóm chọn ở màn Ôn luyện: một phần, hoặc cả đề.
class PracticeGroup {
  const PracticeGroup._(this.code, this.title, this.part);
  factory PracticeGroup.part(PracticePart p) =>
      PracticeGroup._(p.name, p.title, p);

  static const PracticeGroup exam = PracticeGroup._(
    'exam',
    'Giống đề thi',
    null,
  );

  /// Mã lưu trong lịch sử: tên phần hoặc `exam`.
  final String code;
  final String title;
  final PracticePart? part;

  static final List<PracticeGroup> all = [
    for (final p in PracticePart.values) PracticeGroup.part(p),
    exam,
  ];
}

enum PracticeType { number, letter, choice, signs }

class PracticeItem {
  const PracticeItem({
    required this.id,
    required this.exam,
    required this.no,
    required this.part,
    required this.image,
    required this.type,
    required this.answer,
    this.options = const [],
    this.numbers = const [],
    this.result,
  });

  factory PracticeItem.fromJson(Map<String, dynamic> j) {
    final type = PracticeType.values.byName(j['type'] as String);
    final raw = j['answer'];
    final answer = switch (type) {
      PracticeType.number => '${raw as int}',
      PracticeType.letter => (raw as String).toUpperCase(),
      PracticeType.choice => raw as String,
      // 3 dấu, ví dụ "+-+".
      PracticeType.signs => (raw as List).map((e) => '$e').join(),
    };
    var numbers = <String>[];
    String? result;
    if (type == PracticeType.signs) {
      // `display` chứa cả dấu đúng ("15 + 13 − 11 + 7 = 24"): chỉ lấy
      // các số, tuyệt đối không hiển thị chuỗi này.
      final parts = (j['display'] as String).split('=');
      numbers = RegExp(r'\d+')
          .allMatches(parts.first)
          .map((m) => m[0]!)
          .toList();
      result = parts.last.trim();
    }
    return PracticeItem(
      id: j['id'] as String,
      exam: j['exam'] as int,
      no: j['no'] as int,
      part: PracticePart.fromCode(j['part'] as String),
      image: j['image'] as String,
      type: type,
      answer: answer,
      options: [for (final o in (j['options'] as List?) ?? const []) '$o'],
      numbers: numbers,
      result: result,
    );
  }

  final String id;
  final int exam;
  final int no;
  final PracticePart part;
  final String image;
  final PracticeType type;

  /// Đáp án chuẩn dạng chuỗi (số, chữ cái hoa, lựa chọn, hoặc "+-+").
  final String answer;
  final List<String> options;

  /// Dạng `signs`: các số in trên đề (4 số) và vế phải.
  final List<String> numbers;
  final String? result;

  /// Chấm một câu trả lời [given] (chuỗi rỗng/null = bỏ trống = sai).
  /// Dạng `signs`: [given] gồm 3 ký tự '+', '-' hoặc ' ' (chưa chọn).
  bool isCorrect(String? given) {
    if (given == null) return false;
    final g = given.trim();
    if (g.isEmpty) return false;
    return switch (type) {
      PracticeType.number => int.tryParse(g) == int.parse(answer),
      PracticeType.letter => g.toUpperCase() == answer,
      PracticeType.choice => given == answer,
      PracticeType.signs => given == answer,
    };
  }
}

class PracticeBank {
  const PracticeBank(this.items, this.pointsPerQuestion);

  factory PracticeBank.fromJson(Map<String, dynamic> j) => PracticeBank([
    for (final e in j['items'] as List)
      PracticeItem.fromJson(e as Map<String, dynamic>),
  ], j['points_per_question'] as int);

  factory PracticeBank.fromJsonString(String s) =>
      PracticeBank.fromJson(jsonDecode(s) as Map<String, dynamic>);

  static Future<PracticeBank> load() async => PracticeBank.fromJsonString(
    await rootBundle.loadString(PracticeConfig.contentAsset),
  );

  final List<PracticeItem> items;
  final int pointsPerQuestion;

  List<PracticeItem> ofPart(PracticePart p) => [
    for (final i in items)
      if (i.part == p) i,
  ];

  /// Bốc một vòng: nhóm theo phần = 5 câu ngẫu nhiên không trùng trong
  /// phần đó; "Giống đề thi" = 5 câu mỗi phần theo thứ tự phần.
  List<PracticeItem> draw(PracticeGroup group, Random rng) {
    List<PracticeItem> pick(PracticePart p) =>
        (ofPart(p)..shuffle(rng)).take(PracticeConfig.perPart).toList();
    final part = group.part;
    if (part != null) return pick(part);
    return [for (final p in PracticePart.values) ...pick(p)];
  }
}

final practiceBankProvider = FutureProvider<PracticeBank>(
  (ref) => PracticeBank.load(),
);

/// Nguồn ngẫu nhiên (test ghi đè bằng `Random(seed)`).
final practiceRandomProvider = Provider<Random>((ref) => Random());

/// Kết quả một vòng đã nộp.
class PracticeResult {
  PracticeResult({
    required this.group,
    required this.items,
    required this.answers,
    required this.pointsPerQuestion,
  }) : correct = [for (final i in items) i.isCorrect(answers[i.id])];

  final PracticeGroup group;
  final List<PracticeItem> items;

  /// Câu trả lời của bé theo id câu hỏi.
  final Map<String, String> answers;
  final int pointsPerQuestion;
  final List<bool> correct;

  int get total => items.length;
  int get correctCount => correct.where((c) => c).length;
  int get points => correctCount * pointsPerQuestion;
  int get maxPoints => total * pointsPerQuestion;

  Map<String, dynamic> toHistoryJson(DateTime now) => {
    'date': now.toIso8601String(),
    'group': group.code,
    'points': points,
    'correct': correctCount,
    'total': total,
  };
}
