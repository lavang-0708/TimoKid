/// Một máy đang dùng mỗi tài khoản (T-restore). Mỗi lần cài app có một mã
/// máy ngẫu nhiên (lưu trong `settings` chung của máy, khóa `sync_*` nên
/// không bao giờ gửi/nhận qua bộ đồng bộ). Đăng nhập thành công thì ghi
/// dấu `active_device` = `{device_id, at}` lên server; máy khác thấy dấu
/// của máy mới hơn mình thì tự đăng xuất.
///
/// Không đổi schema: dấu là một dòng `settings` chung của gia đình
/// (`child_id` null, khóa `active_device`). Chỉ mục duy nhất của bảng là
/// chỉ mục biểu thức nên không `on_conflict` được: ghi bằng PATCH, nếu
/// chưa có dòng thì POST (thua cuộc đua 409 thì PATCH lại).
library;

import 'dart:convert';

import '../database/app_database.dart';
import '../database/daos.dart' show newId;
import 'neon_client.dart';

const activeDeviceKey = 'active_device';
const deviceIdKey = 'sync_device_id';
const loginAtKey = 'sync_login_at';

class ActiveDevice {
  ActiveDevice({
    required this.db,
    required this.client,
    DateTime Function()? nowUtc,
  }) : _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final AppDatabase db;
  final NeonClient client;
  final DateTime Function() _nowUtc;

  Future<String?> _str(String key) async {
    final raw = await db.settingsDao.getValue(key: key);
    if (raw == null) return null;
    try {
      final v = jsonDecode(raw);
      return v is String ? v : null;
    } on FormatException {
      return null;
    }
  }

  /// Mã máy (tạo lần đầu cần tới).
  Future<String> deviceId() async {
    final cur = await _str(deviceIdKey);
    if (cur != null && cur.isNotEmpty) return cur;
    final id = newId();
    await db.settingsDao.setValue(key: deviceIdKey, value: jsonEncode(id));
    return id;
  }

  Future<DateTime?> loginAt() async {
    final s = await _str(loginAtKey);
    return s == null ? null : DateTime.tryParse(s);
  }

  /// Đăng nhập xong: ghi giờ đăng nhập trên máy rồi chiếm dấu trên server.
  /// Lỗi mạng bỏ qua (lượt đồng bộ sau sẽ chiếm lại).
  Future<void> markLogin() async {
    final now = _nowUtc();
    await db.settingsDao.setValue(
      key: loginAtKey,
      value: jsonEncode(now.toIso8601String()),
    );
    try {
      await _writeMarker(now);
    } on NeonException {
      // bỏ qua
    }
  }

  Future<void> _writeMarker(DateTime at) async {
    final value = {'device_id': await deviceId(), 'at': at.toIso8601String()};
    Future<bool> patch() async {
      final res = await client.api(
        'PATCH',
        'settings',
        query: {'child_id': 'is.null', 'key': 'eq.$activeDeviceKey'},
        body: {'value': value, 'updated_at': at.toIso8601String()},
        prefer: 'return=representation',
      );
      final b = res.body;
      return b is List && b.isNotEmpty;
    }

    if (await patch()) return;
    try {
      await client.api(
        'POST',
        'settings',
        body: [
          {
            'child_id': null,
            'key': activeDeviceKey,
            'value': value,
            'created_at': at.toIso8601String(),
            'updated_at': at.toIso8601String(),
          },
        ],
        prefer: 'return=minimal',
      );
    } on NeonException catch (e) {
      // Máy khác vừa tạo dòng: ghi đè lên.
      if (e.kind != NeonErrorKind.client) rethrow;
      await patch();
    }
  }

  /// Máy khác đã đăng nhập sau máy này chưa? Chưa có dấu (hoặc dấu cũ hơn
  /// lần đăng nhập của máy này, vd ghi lúc đăng nhập bị lỗi) thì chiếm dấu.
  Future<bool> takenOverByOther() async {
    final res = await client.api(
      'GET',
      'settings',
      query: {
        'select': 'value',
        'child_id': 'is.null',
        'key': 'eq.$activeDeviceKey',
        'limit': '1',
      },
    );
    final b = res.body;
    final mine = await deviceId();
    var login = await loginAt();
    if (login == null) {
      // Đăng nhập từ trước bản này (chưa có giờ đăng nhập): coi như đăng
      // nhập từ lúc này, không bị đăng xuất bất ngờ; chỉ dấu của máy khác
      // mới hơn thời điểm này mới đá máy.
      login = _nowUtc();
      await db.settingsDao.setValue(
        key: loginAtKey,
        value: jsonEncode(login.toIso8601String()),
      );
    }
    if (b is List && b.isNotEmpty && b.first is Map) {
      final v = (b.first as Map)['value'];
      if (v is Map) {
        final other = v['device_id'];
        if (other == mine) return false;
        final at = DateTime.tryParse('${v['at']}');
        if (other is String && at != null && at.isAfter(login)) return true;
      }
    }
    // Chưa có dấu / dấu cũ hơn: chiếm dấu.
    try {
      await _writeMarker(_nowUtc());
    } on NeonException {
      // bỏ qua
    }
    return false;
  }
}
