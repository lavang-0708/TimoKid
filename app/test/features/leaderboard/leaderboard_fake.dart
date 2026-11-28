/// Neon giả cho test Bảng vinh danh: `/token` + `rpc/leaderboard`.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timokid/core/sync/session_store.dart';

import '../../core/sync/fake_neon.dart';

class FakeLeaderboardApi {
  FakeLeaderboardApi(this.rows) {
    client = MockClient(_handle);
  }

  late final MockClient client;

  /// Hàng trả về theo (board, period); mặc định dùng [rows].
  List<Map<String, Object?>> rows;
  Map<String, List<Map<String, Object?>>> byKey = {};
  bool offline = false;
  int? status;
  final List<Map<String, Object?>> calls = [];
  final MemorySessionStore store = MemorySessionStore();

  void signIn() {
    store.data['auth_cookie'] = 'neon-auth.session_token=abc123';
  }

  Future<http.Response> _handle(http.Request req) async {
    if (offline) throw http.ClientException('down');
    final path = req.url.path;
    if (path.endsWith('/token')) {
      return http.Response(jsonEncode({'token': FakeNeon.jwt()}), 200);
    }
    if (path.endsWith('/rpc/leaderboard')) {
      final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
      calls.add(body);
      if (status != null) {
        return http.Response(jsonEncode({'message': 'x'}), status!);
      }
      final key = '${body['p_board']}/${body['p_period']}';
      return http.Response(
        jsonEncode(byKey[key] ?? rows),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response('{}', 404);
  }
}

Map<String, Object?> lbRow(
  int rank,
  String name, {
  bool me = false,
  int floors = 0,
  int stars = 0,
  int arena = 0,
  int xu = 0,
  int gem = 0,
}) => {
  'rank': rank,
  'name': name,
  'is_me': me,
  'floors': floors,
  'stars': stars,
  'arena': arena,
  'xu': xu,
  'gem': gem,
};
