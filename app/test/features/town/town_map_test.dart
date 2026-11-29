/// Widget test cho bản đồ thị trấn v3b (C): nền + 17 lớp động (9 lớp
/// hiện ở t = 0) + 6 vùng bấm (5 khu + nhà hồng về Phòng), chuyển
/// động tắt được qua cổng [AnimationGate].
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timokid/core/animation/animation_gate.dart';
import 'package:timokid/core/database/models.dart';
import 'package:timokid/features/arena/arena_config.dart';
import 'package:timokid/features/leaderboard/hall_of_fame_config.dart';
import 'package:timokid/features/town/town_assets.dart';
import 'package:timokid/features/town/town_map.dart';
import 'package:timokid/features/town/town_roads.dart';

/// Bản đồ 800x450 (đúng 16:9) trong SizedBox nên khung 1600x900 co đúng
/// một nửa; đổi điểm khung nền sang tọa độ màn hình.
Offset toScreen(Offset framePoint) => Offset(
  framePoint.dx / townFrameWidth * 800,
  framePoint.dy / townFrameHeight * 450,
);

Offset polygonCentroid(List<Offset> poly) {
  var area = 0.0, cx = 0.0, cy = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i], b = poly[(i + 1) % poly.length];
    final cross = a.dx * b.dy - b.dx * a.dy;
    area += cross;
    cx += (a.dx + b.dx) * cross;
    cy += (a.dy + b.dy) * cross;
  }
  area /= 2;
  return Offset(cx / (6 * area), cy / (6 * area));
}

void main() {
  const statuses = [
    StageStatus.notStarted,
    StageStatus.notStarted,
    StageStatus.notStarted,
    StageStatus.notStarted,
    StageStatus.notStarted,
  ];

  Future<void> pumpMap(
    WidgetTester tester, {
    void Function(int index)? onAreaTap,
    VoidCallback? onRoomTap,
    VoidCallback? onArenaTap,
    VoidCallback? onHallOfFameTap,
    bool? hallOfFameArt,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 450,
            child: TownMap(
              statuses: statuses,
              onAreaTap: onAreaTap ?? (_) {},
              onRoomTap: onRoomTap ?? () {},
              onArenaTap: onArenaTap,
              onHallOfFameTap: onHallOfFameTap,
              hallOfFameArt: hallOfFameArt ?? hallOfFameArtReady,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('cổng tắt: đủ 9 lớp động hiện ở t=0 + 6 vùng bấm', (
    tester,
  ) async {
    await pumpMap(tester);

    // Ở t = 0: xe 1, xe 2 đang chạy ↘ (biến thể dr), người 1 đang
    // đi ↗ (biến thể ur, khung a), người 2 đang đi ↙ (biến thể dr
    // lật ngang, khung a) — xem `town_roads_test.dart`.
    for (final layer in [
      'cloud_01',
      'cloud_02',
      'cloud_03',
      'car_01_dr',
      'car_02_ur',
      'person_01_ur_a',
      'person_02_dr_a',
      'tree_01',
      'tree_02',
    ]) {
      expect(
        find.byKey(Key('town-layer-$layer')),
        findsOneWidget,
        reason: 'thiếu lớp động $layer',
      );
    }
    // Các biến thể khác không hiện ở t = 0 (chỉ 1 biến thể/xe/người
    // hiện ra tại một thời điểm).
    for (final layer in [
      'car_01_ur',
      'car_02_dr',
      'person_01_dr_a',
      'person_01_dr_b',
      'person_01_ur_b',
      'person_02_dr_b',
      'person_02_ur_a',
      'person_02_ur_b',
    ]) {
      expect(
        find.byKey(Key('town-layer-$layer')),
        findsNothing,
        reason: 'lớp $layer không được hiện ở t=0',
      );
    }
    for (var i = 0; i < 5; i++) {
      expect(find.byKey(Key('town-stage-$i-button')), findsOneWidget);
    }
    expect(find.byKey(const Key('town-room-house-button')), findsOneWidget);
  });

  testWidgets('bấm chặng 0 gọi onAreaTap(0), bấm nhà hồng gọi onRoomTap', (
    tester,
  ) async {
    var tapped = -1;
    var roomTapped = false;
    await pumpMap(
      tester,
      onAreaTap: (i) => tapped = i,
      onRoomTap: () => roomTapped = true,
    );

    await tester.tap(find.byKey(const Key('town-stage-0-button')));
    await tester.pump();
    expect(tapped, 0);

    await tester.tap(find.byKey(const Key('town-room-house-button')));
    await tester.pump();
    expect(roomTapped, isTrue);
  });

  testWidgets(
    'bấm trọng tâm từng ô đất thì gọi đúng khu / Phòng / Đấu trường',
    (tester) async {
      final tapped = <String>[];
      await pumpMap(
        tester,
        onAreaTap: (i) => tapped.add('area$i'),
        onRoomTap: () => tapped.add('room'),
        onArenaTap: () => tapped.add('arena'),
      );

      final lots = {
        for (var i = 0; i < townAreas.length; i++) 'area$i': townAreas[i].lot,
        'room': roomBuildingLot,
        'arena': arenaTownLot,
      };
      for (final e in lots.entries) {
        await tester.tapAt(toScreen(polygonCentroid(e.value)));
        await tester.pump();
        expect(tapped, [e.key], reason: 'trọng tâm ô ${e.key}');
        tapped.clear();
      }
    },
  );

  testWidgets('bấm ô vòng quay ngựa gỗ hay mặt đường thì không có gì xảy ra', (
    tester,
  ) async {
    final tapped = <String>[];
    await pumpMap(
      tester,
      onAreaTap: (i) => tapped.add('area$i'),
      onRoomTap: () => tapped.add('room'),
      onArenaTap: () => tapped.add('arena'),
    );

    await tester.tapAt(toScreen(const Offset(1400, 250))); // vòng quay
    await tester.pump();
    await tester.tapAt(toScreen(const Offset(1150, 250))); // mặt đường
    await tester.pump();
    expect(tapped, isEmpty);
  });

  testWidgets('cổng bật: xe chạy ↘ nên vị trí đổi sau 500 ms', (tester) async {
    AnimationGate.enabled = true;
    addTearDown(() => AnimationGate.enabled = false);
    await pumpMap(tester);

    final car = find.byKey(const Key('town-layer-car_01_dr'));
    final before = tester.getTopLeft(car);
    await tester.pump(const Duration(milliseconds: 500));
    final after = tester.getTopLeft(car);
    // Xe hồng chạy ↘ dọc D2 (30 giây một lượt): sau 500 ms phải
    // dịch sang phải VÀ xuống dưới vài dp.
    expect(after.dx, greaterThan(before.dx));
    expect(after.dy, greaterThan(before.dy));
  });

  testWidgets('mặc định (cờ tắt) không có Đài vinh danh trên bản đồ', (
    tester,
  ) async {
    expect(hallOfFameArtReady, isFalse);
    await pumpMap(tester, onHallOfFameTap: () {});
    expect(find.byKey(const Key('town-hall-of-fame')), findsNothing);
    expect(find.byKey(const Key('town-hall-of-fame-building')), findsNothing);
    expect(find.byKey(const Key('town-hall-of-fame-sign')), findsNothing);
  });

  testWidgets('ép cờ bật: có công trình + vùng bấm + biển, bấm thì mở Bảng', (
    tester,
  ) async {
    var opened = 0;
    final tapped = <String>[];
    await pumpMap(
      tester,
      hallOfFameArt: true,
      onArenaTap: () => tapped.add('arena'),
      onHallOfFameTap: () => opened++,
    );
    expect(find.byKey(const Key('town-hall-of-fame')), findsOneWidget);
    expect(find.text('Vinh danh'), findsOneWidget);

    // Phần có hình của ảnh phủ đúng (1335, 95, 261, 224) khung 1600x900.
    final box = tester.getRect(
      find.byKey(const Key('town-hall-of-fame-building')),
    );
    final k = hallOfFameTownScale / 2; // khung -> màn 800 px
    expect(box.left + 186 * k, closeTo(1335 / 2, 0.1));
    expect(box.top + 42 * k, closeTo(95 / 2, 0.1));
    expect(box.width, closeTo(1024 * k, 0.1));

    await tester.tapAt(toScreen(polygonCentroid(hallOfFameTownLot)));
    await tester.pump();
    expect(opened, 1);

    await tester.tapAt(toScreen(hallOfFameTownSignAnchor));
    await tester.pump();
    expect(opened, 2);

    // Bấm khu Đấu trường vẫn đúng chỗ, không bị Đài chặn.
    await tester.tapAt(toScreen(polygonCentroid(arenaTownLot)));
    await tester.pump();
    expect(tapped, ['arena']);
    expect(opened, 2);
  });

  testWidgets('Đấu trường: ảnh vẽ đúng khung (1248, 542, 307, 192)', (
    tester,
  ) async {
    await pumpMap(tester, onArenaTap: () {});
    final img = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == arenaBuildingAsset,
    );
    final r = tester.getRect(img);
    expect(r.left, closeTo(1248 / 2, 0.1));
    expect(r.top, closeTo(542 / 2, 0.1));
    expect(r.width, closeTo(307 / 2, 0.1));
    expect(r.height, closeTo(192 / 2, 0.1));
  });
}
