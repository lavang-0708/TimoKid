import 'package:flutter_test/flutter_test.dart';
import 'package:timokid/core/sync/neon_client.dart';
import 'package:timokid/features/leaderboard/leaderboard_service.dart';

import 'leaderboard_fake.dart';

void main() {
  LeaderboardService make(FakeLeaderboardApi api) =>
      LeaderboardService(NeonClient(client: api.client, store: api.store));

  test('formatViNumber dùng dấu chấm ngăn nghìn', () {
    expect(formatViNumber(0), '0');
    expect(formatViNumber(999), '999');
    expect(formatViNumber(1234), '1.234');
    expect(formatViNumber(1234567), '1.234.567');
  });

  test('parse JSON, gửi đúng body và chữ giá trị theo bảng', () async {
    final api = FakeLeaderboardApi([
      lbRow(1, 'Mít', floors: 1234, stars: 56, arena: 90, xu: 1500, gem: 3),
      lbRow(2, 'Na', me: true),
    ])..signIn();
    final rows = await make(api)
        .fetch(LeaderboardBoard.xu, LeaderboardPeriod.all);

    expect(api.calls.single, {
      'p_board': 'xu',
      'p_period': 'all',
      'p_limit': 50,
    });
    expect(rows, hasLength(2));
    expect(rows[0].name, 'Mít');
    expect(rows[1].isMe, isTrue);
    final r = rows[0];
    expect(r.valueText(LeaderboardBoard.achievement), '1.234 tầng · 56 sao');
    expect(r.valueText(LeaderboardBoard.arena), '90 điểm');
    expect(r.valueText(LeaderboardBoard.xu), '1.500 xu');
    expect(r.valueText(LeaderboardBoard.gem), '3 kim cương');
  });

  test('không có phiên thì báo đăng nhập lại, không gọi mạng', () async {
    final api = FakeLeaderboardApi([]);
    await expectLater(
      make(api).fetch(LeaderboardBoard.xu, LeaderboardPeriod.week),
      throwsA(
        isA<LeaderboardException>().having(
          (e) => e.kind,
          'kind',
          LeaderboardErrorKind.signIn,
        ),
      ),
    );
    expect(api.calls, isEmpty);
  });

  test('mất mạng thì báo offline; 500 thì báo lỗi chung', () async {
    final api = FakeLeaderboardApi([])
      ..signIn()
      ..offline = true;
    await expectLater(
      make(api).fetch(LeaderboardBoard.arena, LeaderboardPeriod.week),
      throwsA(
        isA<LeaderboardException>().having(
          (e) => e.message,
          'message',
          'Cần kết nối mạng để xem Bảng vinh danh',
        ),
      ),
    );
    api
      ..offline = false
      ..status = 500;
    await expectLater(
      make(api).fetch(LeaderboardBoard.arena, LeaderboardPeriod.week),
      throwsA(
        isA<LeaderboardException>().having(
          (e) => e.kind,
          'kind',
          LeaderboardErrorKind.other,
        ),
      ),
    );
  });
}
