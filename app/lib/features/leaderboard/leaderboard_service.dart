/// Bảng vinh danh: gọi RPC `public.leaderboard` (Neon Data API) qua
/// [NeonClient] có sẵn của bộ đồng bộ. Cần phiên đăng nhập; không có phiên,
/// hết hạn hoặc mất mạng thì ném [LeaderboardException] để màn hiện thông
/// báo thân thiện.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/neon_client.dart';
import '../../core/sync/sync_providers.dart';

enum LeaderboardBoard {
  achievement('achievement', 'Thành tích'),
  arena('arena', 'Đấu trường'),
  xu('xu', 'Xu'),
  gem('gem', 'Kim cương');

  const LeaderboardBoard(this.code, this.label);
  final String code;
  final String label;
}

enum LeaderboardPeriod {
  week('week', 'Tuần này'),
  all('all', 'Mọi lúc');

  const LeaderboardPeriod(this.code, this.label);
  final String code;
  final String label;
}

/// Số theo kiểu Việt: 1234 -> "1.234".
String formatViNumber(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

class LeaderboardRow {
  const LeaderboardRow({
    required this.rank,
    required this.name,
    required this.isMe,
    this.floors = 0,
    this.stars = 0,
    this.arena = 0,
    this.xu = 0,
    this.gem = 0,
  });

  factory LeaderboardRow.fromJson(Map<String, Object?> j) {
    int n(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return LeaderboardRow(
      rank: n(j['rank']),
      name: '${j['name'] ?? ''}'.trim(),
      isMe: j['is_me'] == true,
      floors: n(j['floors']),
      stars: n(j['stars']),
      arena: n(j['arena']),
      xu: n(j['xu']),
      gem: n(j['gem']),
    );
  }

  final int rank;
  final String name;
  final bool isMe;
  final int floors;
  final int stars;
  final int arena;
  final int xu;
  final int gem;

  /// Chữ giá trị theo bảng.
  String valueText(LeaderboardBoard board) => switch (board) {
    LeaderboardBoard.achievement =>
      '${formatViNumber(floors)} tầng · ${formatViNumber(stars)} sao',
    LeaderboardBoard.arena => '${formatViNumber(arena)} điểm',
    LeaderboardBoard.xu => '${formatViNumber(xu)} xu',
    LeaderboardBoard.gem => '${formatViNumber(gem)} kim cương',
  };
}

enum LeaderboardErrorKind { offline, signIn, other }

class LeaderboardException implements Exception {
  LeaderboardException(this.kind);
  final LeaderboardErrorKind kind;

  String get message => switch (kind) {
    LeaderboardErrorKind.offline => 'Cần kết nối mạng để xem Bảng vinh danh',
    LeaderboardErrorKind.signIn =>
      'Hãy đăng nhập lại để xem Bảng vinh danh nhé',
    LeaderboardErrorKind.other =>
      'Chưa tải được Bảng vinh danh, bạn thử lại sau nhé',
  };

  @override
  String toString() => 'LeaderboardException($kind)';
}

class LeaderboardService {
  LeaderboardService(this._client);
  final NeonClient _client;

  Future<List<LeaderboardRow>> fetch(
    LeaderboardBoard board,
    LeaderboardPeriod period, {
    int limit = 50,
  }) async {
    try {
      if (!await _client.hasSession()) {
        throw LeaderboardException(LeaderboardErrorKind.signIn);
      }
      final res = await _client.api(
        'POST',
        'rpc/leaderboard',
        body: {
          'p_board': board.code,
          'p_period': period.code,
          'p_limit': limit,
        },
      );
      final body = res.body;
      if (body is! List) return const [];
      return [
        for (final r in body)
          if (r is Map) LeaderboardRow.fromJson(r.cast<String, Object?>()),
      ];
    } on LeaderboardException {
      rethrow;
    } on NeonException catch (e) {
      throw LeaderboardException(switch (e.kind) {
        NeonErrorKind.network => LeaderboardErrorKind.offline,
        NeonErrorKind.auth => LeaderboardErrorKind.signIn,
        _ => LeaderboardErrorKind.other,
      });
    }
  }
}

final leaderboardServiceProvider = Provider<LeaderboardService>(
  (ref) => LeaderboardService(ref.watch(neonClientProvider)),
);
