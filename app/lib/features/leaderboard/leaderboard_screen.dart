/// Bảng vinh danh — route `/leaderboard`: xếp hạng giữa mọi người chơi
/// theo 4 bảng (Thành tích, Đấu trường, Xu, Kim cương) x 2 kỳ (Tuần này,
/// Mọi lúc). Bên trái bục top 3, bên phải danh sách hạng 4 trở đi, dưới
/// cùng ghim dòng "Bạn".
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/round_back_button.dart';
import 'hall_of_fame_config.dart';
import 'leaderboard_service.dart';

const Color _cream = Color(0xFFFFF6E8);
const Color _plum = Color(0xFF6C4C8C);
const Color _gold = Color(0xFFE0A21A);
const Color _silver = Color(0xFF8FA3B8);
const Color _bronze = Color(0xFFC07A45);
const String _font = 'Nunito';

class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  static const String route = '/leaderboard';

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  LeaderboardBoard _board = LeaderboardBoard.achievement;
  LeaderboardPeriod _period = LeaderboardPeriod.week;
  List<LeaderboardRow>? _rows;
  LeaderboardException? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _rows = null;
      _error = null;
    });
    try {
      final rows = await ref
          .read(leaderboardServiceProvider)
          .fetch(_board, _period);
      if (!mounted || seq != _seq) return;
      setState(() => _rows = rows);
    } on LeaderboardException catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = e);
    } on Object {
      if (!mounted || seq != _seq) return;
      setState(() => _error = LeaderboardException(LeaderboardErrorKind.other));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('leaderboard-screen'),
      backgroundColor: _cream,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hallOfFameScreenArtReady) ...[
            Image.asset(
              hallOfFameBackgroundAsset,
              key: const Key('leaderboard-bg'),
              fit: BoxFit.cover,
            ),
            // Lớp phủ kem nhạt để chữ, bục và danh sách luôn đọc được.
            const ColoredBox(color: Color(0x33FFF6E8)),
          ],
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                children: [
                  _header(),
                  const SizedBox(height: 6),
                  Expanded(child: _body()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Row(
      children: [
        RoundBackButton(size: compact ? 40 : 44),
        SizedBox(width: compact ? 6 : 10),
        Text(
          'Bảng vinh danh',
          style: TextStyle(
            fontFamily: _font,
            fontSize: compact ? 16 : 22,
            fontWeight: FontWeight.w900,
            color: _plum,
          ),
        ),
        SizedBox(width: compact ? 6 : 12),
        Expanded(
          child: Align(
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _pill(
                [for (final b in LeaderboardBoard.values) b.label],
                LeaderboardBoard.values.indexOf(_board),
                (i) {
                  _board = LeaderboardBoard.values[i];
                  _load();
                },
                'lb-tab-',
                [for (final b in LeaderboardBoard.values) b.code],
                height: 36,
                fontSize: compact ? 12 : 14,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _pill(
          [for (final p in LeaderboardPeriod.values) p.label],
          LeaderboardPeriod.values.indexOf(_period),
          (i) {
            _period = LeaderboardPeriod.values[i];
            _load();
          },
          'lb-period-',
          [for (final p in LeaderboardPeriod.values) p.code],
          height: 30,
          fontSize: compact ? 11 : 12,
        ),
      ],
    );
  }

  Widget _pill(
    List<String> labels,
    int selected,
    ValueChanged<int> onSelect,
    String keyPrefix,
    List<String> codes, {
    required double height,
    required double fontSize,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(height),
        border: Border.all(color: _plum.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              key: Key('$keyPrefix${codes[i]}'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (i != selected) onSelect(i);
              },
              child: Container(
                height: height - 6,
                padding: EdgeInsets.symmetric(horizontal: fontSize * 0.8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == selected ? _plum : Colors.transparent,
                  borderRadius: BorderRadius.circular(height),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    color: i == selected ? Colors.white : _plum,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body() {
    final error = _error;
    final rows = _rows;
    if (error != null) {
      return _message(error.message, retry: true);
    }
    if (rows == null) {
      return const Center(
        key: Key('lb-loading'),
        child: CircularProgressIndicator(color: _plum),
      );
    }
    if (rows.isEmpty) {
      return _message('Chưa có ai trên bảng – bạn hãy là người đầu tiên nhé!');
    }
    final me = rows.where((r) => r.isMe).firstOrNull;
    final top = rows.take(3).toList();
    final rest = rows.skip(3).toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: _Podium(rows: top, board: _board),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Column(
            children: [
              Expanded(
                child: rest.isEmpty
                    ? const SizedBox.shrink()
                    : ListView.builder(
                        key: const Key('lb-list'),
                        itemCount: rest.length,
                        itemBuilder: (context, i) =>
                            _ListRow(index: i, row: rest[i], board: _board),
                      ),
              ),
              const SizedBox(height: 6),
              _meRow(me),
            ],
          ),
        ),
      ],
    );
  }

  Widget _meRow(LeaderboardRow? me) {
    return Container(
      key: const Key('lb-me-row'),
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _plum,
        borderRadius: BorderRadius.circular(14),
      ),
      child: me == null
          ? const Center(
              child: Text(
                'Chưa có hạng – chơi thêm nhé!',
                style: TextStyle(
                  fontFamily: _font,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            )
          : Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    '#${me.rank}',
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Bạn',
                    style: TextStyle(
                      fontFamily: _font,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      me.valueText(_board),
                      style: const TextStyle(
                        fontFamily: _font,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _message(String text, {bool retry = false}) {
    return Center(
      child: Column(
        key: const Key('lb-empty'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: _font,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _plum,
            ),
          ),
          if (retry) ...[
            const SizedBox(height: 10),
            GestureDetector(
              key: const Key('lb-retry'),
              onTap: _load,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _plum,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Thử lại',
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({required this.index, required this.row, required this.board});

  final int index;
  final LeaderboardRow row;
  final LeaderboardBoard board;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('lb-row-$index'),
      height: 36,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: row.isMe ? const Color(0xFFEBDDF5) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${row.rank}',
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: _plum,
              ),
            ),
          ),
          Expanded(
            child: Text(
              row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF3B2A4D),
              ),
            ),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                row.valueText(board),
                style: const TextStyle(
                  fontFamily: _font,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _plum,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bục top 3: hạng 2 trái, hạng 1 giữa (cao nhất), hạng 3 phải.
class _Podium extends StatelessWidget {
  const _Podium({required this.rows, required this.board});

  final List<LeaderboardRow> rows;
  final LeaderboardBoard board;

  static const _colors = [_gold, _silver, _bronze];
  static const _medals = [
    'assets/images/ui/medal_gold.webp',
    'assets/images/ui/medal_silver.webp',
    'assets/images/ui/medal_bronze.webp',
  ];
  static const _heights = [1.0, 0.7, 0.5];

  @override
  Widget build(BuildContext context) {
    // Thứ tự vẽ: hạng 2, hạng 1, hạng 3 (chỉ số 1, 0, 2).
    const order = [1, 0, 2];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final i in order)
          Expanded(
            child: i < rows.length
                ? _column(i, rows[i])
                : const SizedBox.shrink(),
          ),
      ],
    );
  }

  Widget _column(int i, LeaderboardRow row) {
    return Padding(
      key: Key('lb-podium-${i + 1}'),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: LayoutBuilder(
        builder: (context, c) {
          final avatar = (c.maxWidth * 0.5).clamp(26.0, 48.0);
          // Phần chữ phía trên bục: avatar + tên + giá trị.
          final head = avatar + 4 + 18 + 16 + 6;
          final blockMax = (c.maxHeight - head).clamp(24.0, 400.0);
          final block = (blockMax * _heights[i]).clamp(24.0, blockMax);
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: avatar,
                height: avatar,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: row.isMe ? _plum : const Color(0xFFE4D6F0),
                  shape: BoxShape.circle,
                  border: Border.all(color: _colors[i], width: 3),
                ),
                child: Text(
                  row.name.isEmpty ? '?' : row.name.characters.first,
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: avatar * 0.45,
                    fontWeight: FontWeight.w900,
                    color: row.isMe ? Colors.white : _plum,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 18,
                width: double.infinity,
                child: Text(
                  row.name,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF3B2A4D),
                  ),
                ),
              ),
              SizedBox(
                height: 16,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    row.valueText(board),
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _plum,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                height: block,
                alignment: Alignment.topCenter,
                padding: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: _colors[i],
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(10),
                  ),
                ),
                child: block < 48
                    ? _rankText(row.rank)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: (block - 34).clamp(0.0, 30.0),
                            child: Image.asset(
                              _medals[i],
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                          _rankText(row.rank),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _rankText(int rank) => Text(
    '$rank',
    style: const TextStyle(
      fontFamily: _font,
      fontSize: 20,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    ),
  );
}
