/// Ôn luyện — route `/practice`: chọn nhóm, làm một vòng, xem kết quả.
///
/// Ba pha trong một màn: chọn nhóm → làm vòng (mỗi lần một câu, không
/// hiện đúng/sai, không gợi ý, không giờ) → kết quả (✓/✗, không bao giờ
/// lộ đáp án đúng). Ảnh đề hiển thị nguyên bản. Không thưởng xu/kim cương.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/database_provider.dart';
import '../../core/widgets/round_back_button.dart';
import '../town/town_screen.dart';
import 'practice_content.dart';

const Color _cream = Color(0xFFFFF6E8);
const Color _plum = Color(0xFF6C4C8C);
const Color _green = Color(0xFF3FA66B);
const Color _red = Color(0xFFD9534F);
const String _font = 'Nunito';

const Color _border = Color(0xFFE3D3BC);
const List<BoxShadow> _softShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 3), blurRadius: 8),
];

BoxDecoration _cardDecoration(
  Color color, {
  double radius = 20,
  bool shadow = true,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: _border, width: 2),
  boxShadow: shadow ? _softShadow : null,
);

enum _Phase { home, round, result }

class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key});

  static const String route = '/practice';

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  _Phase _phase = _Phase.home;
  PracticeGroup? _group;
  List<PracticeItem> _items = const [];
  final Map<String, String> _answers = {};
  int _index = 0;
  PracticeResult? _result;

  void _start(PracticeBank bank, PracticeGroup group) {
    setState(() {
      _group = group;
      _items = bank.draw(group, ref.read(practiceRandomProvider));
      _answers.clear();
      _index = 0;
      _phase = _Phase.round;
    });
  }

  void _setAnswer(PracticeItem item, String value) {
    setState(() {
      if (value.trim().isEmpty) {
        _answers.remove(item.id);
      } else {
        _answers[item.id] = value;
      }
    });
  }

  int get _unanswered =>
      _items.where((i) => !_answers.containsKey(i.id)).length;

  Future<void> _submit(PracticeBank bank) async {
    final left = _unanswered;
    if (left > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          key: const Key('practice-submit-dialog'),
          backgroundColor: _cream,
          content: Text(
            'Còn $left câu chưa làm. Nộp bài?',
            style: const TextStyle(
              fontFamily: _font,
              fontWeight: FontWeight.w800,
            ),
          ),
          actions: [
            TextButton(
              key: const Key('practice-submit-cancel'),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Làm tiếp'),
            ),
            FilledButton(
              key: const Key('practice-submit-confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Nộp bài'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final result = PracticeResult(
      group: _group!,
      items: _items,
      answers: Map.of(_answers),
      pointsPerQuestion: bank.pointsPerQuestion,
    );
    setState(() {
      _result = result;
      _phase = _Phase.result;
    });
    await _saveHistory(result);
  }

  /// Lưu lịch sử cục bộ (tối đa 100 vòng gần nhất), không đồng bộ server.
  Future<void> _saveHistory(PracticeResult r) async {
    try {
      final db = ref.read(databaseProvider);
      final dao = db.settingsDao;
      final raw = await dao.getValue(key: PracticeConfig.historyKey);
      final list = raw == null
          ? <dynamic>[]
          : (jsonDecode(raw) as List<dynamic>);
      list.add(r.toHistoryJson(db.clock.now()));
      final kept = list.length > PracticeConfig.historyLimit
          ? list.sublist(list.length - PracticeConfig.historyLimit)
          : list;
      await dao.setValue(
        key: PracticeConfig.historyKey,
        value: jsonEncode(kept),
      );
    } on Object {
      // Lịch sử chỉ là phụ; lỗi lưu không được làm hỏng màn kết quả.
    }
  }

  Future<void> _leaveRound() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        key: const Key('practice-leave-dialog'),
        backgroundColor: _cream,
        content: const Text(
          'Thoát vòng này? Bài làm sẽ không được lưu.',
          style: TextStyle(fontFamily: _font, fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            key: const Key('practice-leave-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Thoát'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => _phase = _Phase.home);
  }

  @override
  Widget build(BuildContext context) {
    final bank = ref.watch(practiceBankProvider);
    return Scaffold(
      key: const Key('practice-screen'),
      backgroundColor: _cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: bank.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Không tải được đề: $e')),
            data: (b) => switch (_phase) {
              _Phase.home => _home(b),
              _Phase.round => _round(b),
              _Phase.result => _resultView(b),
            },
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- home

  Widget _home(PracticeBank bank) {
    Widget card(PracticeGroup g) {
      final exam = g.part == null;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Ink(
            decoration: exam
                ? BoxDecoration(
                    color: _plum,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: _softShadow,
                  )
                : _cardDecoration(Colors.white),
            child: InkWell(
              key: Key('practice-card-${g.code}'),
              borderRadius: BorderRadius.circular(20),
              onTap: () => _start(bank, g),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          g.title,
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: exam ? Colors.white : _plum,
                          ),
                        ),
                        Text(
                          exam
                              ? '5 câu mỗi phần · 25 câu'
                              : '${g.part!.english} · 5 câu',
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: exam ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final g = PracticeGroup.all;
    return Column(
      children: [
        Row(
          children: [
            const RoundBackButton(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ôn luyện TIMO',
                      style: TextStyle(
                        fontFamily: _font,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: _plum,
                      ),
                    ),
                    Text(
                      'Đề TIMO 2 – Vòng Quốc gia 2026',
                      style: TextStyle(
                        fontFamily: _font,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _plum.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: Row(children: [card(g[0]), card(g[1]), card(g[2])]),
              ),
              Expanded(
                child: Row(children: [card(g[3]), card(g[4]), card(g[5])]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- round

  Widget _round(PracticeBank bank) {
    final item = _items[_index];
    final n = _items.length;
    return Column(
      children: [
        Row(
          children: [
            RoundBackButton(
              size: 40,
              tooltip: 'Thoát vòng',
              onPressed: _leaveRound,
            ),
            const SizedBox(width: 8),
            Text(
              'Câu ${_index + 1}/$n',
              key: const Key('practice-header'),
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: _plum,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 34,
                child: _ChipStrip(
                  count: n,
                  current: _index,
                  filled: [for (final i in _items) _answers.containsKey(i.id)],
                  onTap: (i) => setState(() => _index = i),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('practice-submit'),
              style: FilledButton.styleFrom(
                backgroundColor: _plum,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => _submit(bank),
              child: const Text(
                'Nộp bài',
                style: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _QuestionImage(key: ValueKey(item.id), item: item),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 700 ? 200 : 260,
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: _AnswerInput(
                          key: ValueKey('answer-${item.id}'),
                          item: item,
                          value: _answers[item.id] ?? '',
                          onChanged: (v) => _setAnswer(item, v),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('practice-prev'),
                            onPressed: _index > 0
                                ? () => setState(() => _index--)
                                : null,
                            child: const FittedBox(child: Text('Câu trước')),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('practice-next'),
                            onPressed: _index < n - 1
                                ? () => setState(() => _index++)
                                : null,
                            child: const FittedBox(child: Text('Câu sau')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- result

  Widget _resultView(PracticeBank bank) {
    final r = _result!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 220,
            padding: const EdgeInsets.all(10),
            decoration: _cardDecoration(Colors.white),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  child: Text(
                    '${r.points}/${r.maxPoints} điểm',
                    key: const Key('practice-score'),
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: _plum,
                    ),
                  ),
                ),
                Text(
                  'Đúng ${r.correctCount}/${r.total} câu',
                  key: const Key('practice-correct'),
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('practice-again'),
                    style: FilledButton.styleFrom(backgroundColor: _plum),
                    onPressed: () => setState(() => _phase = _Phase.home),
                    child: const Text('Ôn tiếp'),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const Key('practice-exit'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _plum,
                      side: const BorderSide(color: _plum, width: 2),
                    ),
                    onPressed: () => context.go(TownScreen.route),
                    child: const Text('Thoát'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bấm vào câu để xem lại bài làm',
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _plum,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.start,
                  children: [
                    for (var i = 0; i < r.total; i++)
                      _ResultChip(
                        index: i,
                        ok: r.correct[i],
                        onTap: () => _showReview(r, i),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showReview(PracticeResult r, int i) {
    final item = r.items[i];
    final given = r.answers[item.id];
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        key: const Key('practice-review-dialog'),
        backgroundColor: _cream,
        insetPadding: const EdgeInsets.all(10),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _QuestionImage(item: item)),
              const SizedBox(width: 8),
              SizedBox(
                width: 170,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Câu ${i + 1}  ${r.correct[i] ? '✓' : '✗'}',
                      style: TextStyle(
                        fontFamily: _font,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: r.correct[i] ? _green : _red,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      given == null
                          ? 'Bạn chưa trả lời câu này'
                          : 'Bạn trả lời: ${_describeAnswer(item, given)}',
                      key: const Key('practice-review-answer'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: _font,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Đóng'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _describeAnswer(PracticeItem item, String given) {
    if (item.type != PracticeType.signs) return given;
    final nums = item.numbers;
    final b = StringBuffer();
    for (var k = 0; k < nums.length; k++) {
      b.write(nums[k]);
      if (k < 3) {
        final s = k < given.length ? given[k] : ' ';
        b.write(
          s == '-'
              ? ' − '
              : s == '+'
              ? ' + '
              : ' ☐ ',
        );
      }
    }
    return '$b = ${item.result}';
  }
}

/// Ảnh đề nguyên bản, rộng bằng khung; kéo để cuộn dọc, chụm để phóng to.
class _QuestionImage extends StatelessWidget {
  const _QuestionImage({super.key, required this.item});

  final PracticeItem item;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _cardDecoration(Colors.white, radius: 14, shadow: false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            return InteractiveViewer(
              key: const Key('practice-viewer'),
              constrained: false,
              minScale: 1,
              maxScale: 4,
              boundaryMargin: EdgeInsets.zero,
              child: Image.asset(
                item.image,
                key: const Key('practice-question-image'),
                width: w,
                fit: BoxFit.fitWidth,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ChipStrip extends StatelessWidget {
  const _ChipStrip({
    required this.count,
    required this.current,
    required this.filled,
    required this.onTap,
  });

  final int count;
  final int current;
  final List<bool> filled;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (context, i) {
        final isCur = i == current;
        final done = filled[i];
        return GestureDetector(
          key: Key('practice-chip-$i'),
          onTap: () => onTap(i),
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? _plum : Colors.white,
              border: Border.all(
                color: isCur ? const Color(0xFFE0A21A) : _plum,
                width: isCur ? 3 : 1.5,
              ),
            ),
            child: Text(
              '${i + 1}',
              style: TextStyle(
                fontFamily: _font,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: done ? Colors.white : _plum,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResultChip extends StatelessWidget {
  const _ResultChip({
    required this.index,
    required this.ok,
    required this.onTap,
  });

  final int index;
  final bool ok;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('practice-result-chip-$index'),
      onTap: onTap,
      child: Container(
        width: 54,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ok ? _green : _red,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '${index + 1} ${ok ? '✓' : '✗'}',
          style: const TextStyle(
            fontFamily: _font,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Ô trả lời theo dạng câu hỏi. Không hiện đúng/sai.
class _AnswerInput extends StatefulWidget {
  const _AnswerInput({
    super.key,
    required this.item,
    required this.value,
    required this.onChanged,
  });

  final PracticeItem item;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_AnswerInput> createState() => _AnswerInputState();
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _AnswerInputState extends State<_AnswerInput> {
  late final TextEditingController _c = TextEditingController(
    text:
        widget.item.type == PracticeType.number ||
            widget.item.type == PracticeType.letter
        ? widget.value
        : '',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    switch (item.type) {
      case PracticeType.number:
      case PracticeType.letter:
        final number = item.type == PracticeType.number;
        return TextField(
          key: const Key('practice-answer-field'),
          controller: _c,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          textCapitalization: number
              ? TextCapitalization.none
              : TextCapitalization.characters,
          inputFormatters: number
              ? [FilteringTextInputFormatter.digitsOnly]
              : [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z]')),
                  LengthLimitingTextInputFormatter(1),
                  _UpperCase(),
                ],
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: _font,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            hintText: number ? 'Nhập số' : 'Nhập chữ cái',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: widget.onChanged,
        );
      case PracticeType.choice:
        return Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (var i = 0; i < item.options.length; i++)
              ChoiceChip(
                key: Key('practice-option-$i'),
                label: Text(item.options[i]),
                selected: widget.value == item.options[i],
                selectedColor: _plum,
                labelStyle: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w800,
                  color: widget.value == item.options[i] ? Colors.white : _plum,
                ),
                showCheckmark: false,
                onSelected: (_) => widget.onChanged(item.options[i]),
              ),
          ],
        );
      case PracticeType.signs:
        final cur = widget.value.padRight(3);
        void cycle(int k) {
          final next = switch (cur[k]) {
            ' ' => '+',
            '+' => '-',
            _ => ' ',
          };
          widget.onChanged(cur.replaceRange(k, k + 1, next));
        }

        const style = TextStyle(
          fontFamily: _font,
          fontSize: 19,
          fontWeight: FontWeight.w900,
        );
        final nums = item.numbers;
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          runSpacing: 4,
          children: [
            for (var k = 0; k < nums.length; k++) ...[
              Text(nums[k], style: style),
              if (k < 3)
                GestureDetector(
                  key: Key('practice-sign-$k'),
                  onTap: () => cycle(k),
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _plum, width: 2),
                    ),
                    child: Text(
                      cur[k] == '-'
                          ? '−'
                          : cur[k] == '+'
                          ? '+'
                          : '',
                      style: style.copyWith(color: _plum),
                    ),
                  ),
                ),
            ],
            Text('= ${item.result}', style: style),
          ],
        );
    }
  }
}
