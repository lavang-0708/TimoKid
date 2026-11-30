/// Test logic thuần cho bản đồ thị trấn v3b (C): đường đi D1–D6,
/// hướng/lật xe-người, khung bước chân, và vùng bấm 6 công trình.
///
/// Không cần widget: mọi hàm đều ở `town_roads.dart` +
/// `town_assets.dart` nên test chạy nhanh, không phụ thuộc ảnh.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:timokid/features/arena/arena_config.dart';
import 'package:timokid/features/leaderboard/hall_of_fame_config.dart';
import 'package:timokid/features/town/town_assets.dart';
import 'package:timokid/features/town/town_map.dart' show townSignAnchors;
import 'package:timokid/features/town/town_roads.dart';

/// 7 vùng bấm (5 khu + nhà hồng + Đấu trường) là đa giác px khung
/// nền 1600x900; thứ tự: 5 khu theo townAreas, nhà hồng, Đấu trường.
List<List<Offset>> _townLots() => [
  for (final a in townAreas) a.lot,
  roomBuildingLot,
  arenaTownLot,
  // Lô Đài vinh danh (chưa hiện trên bản đồ khi cờ tắt: vòng quay còn
  // vẽ trong nền cũ), vẫn phải tránh đường.
  hallOfFameTownLot,
];

/// [p] cách cạnh nào của [poly] không quá [tol] px.
bool _nearEdge(List<Offset> poly, Offset p, double tol) {
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i], b = poly[(i + 1) % poly.length];
    final ab = b - a;
    final t =
        (((p - a).dx * ab.dx + (p - a).dy * ab.dy) /
                (ab.dx * ab.dx + ab.dy * ab.dy))
            .clamp(0.0, 1.0);
    if ((p - (a + ab * t)).distance <= tol) return true;
  }
  return false;
}

/// Trọng tâm diện tích của đa giác.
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
  group('đường đi: mọi điểm trên tuyến nằm trong vùng đường đã khai báo', () {
    // 4 tuyến: 2 xe chạy giữa làn, 2 người đi trên vỉa hè (lệch
    // tâm 25 px — vẫn phải trong nửa rộng 50 px của đường).
    final routes = <(TownRoute route, bool sidewalk)>[
      (car1Route, false),
      (car2Route, false),
      (walker1Route, true),
      (walker2Route, true),
    ];

    for (final (route, sidewalk) in routes) {
      test('tuyến ${route.waypoints.first} → ${route.waypoints.last}', () {
        // Lấy mẫu mỗi 5 px dọc tuyến (cả chiều xuôi và ngược).
        for (var d = 0.0; d <= route.totalLength; d += 5) {
          for (final forward in [true, false]) {
            final sample = route.sample(d, forward);
            var point = sample.point;
            if (sidewalk) {
              point = sidewalkPoint(point, sample.legUnit);
            }
            expect(
              isOnRoad(point),
              isTrue,
              reason:
                  'điểm $point (d=$d, xuôi=$forward) lệch khỏi vùng đường '
                  '(cách tâm ${distanceToRoads(point).toStringAsFixed(1)} px > 50)',
            );
          }
        }
      });
    }

    test('điểm đầu/cuối tuyến đúng điểm mốc', () {
      // So sánh có dung sai: điểm nội suy bằng số thực nên có thể
      // lệch ~1e-13 so với điểm mốc (in ra giống hệt nhau nhưng
      // `==` vẫn đỏ).
      void expectPoint(Offset actual, Offset expected) {
        expect(
          (actual - expected).distance,
          lessThan(0.001),
          reason: 'điểm $actual lệch điểm mốc $expected',
        );
      }

      expectPoint(car1Route.sample(0, true).point, const Offset(774, 511));
      expectPoint(
        car1Route.sample(car1Route.totalLength, true).point,
        const Offset(1524, 882),
      );
      expectPoint(car2Route.sample(0, true).point, const Offset(856, 783));
      expectPoint(
        car2Route.sample(car2Route.totalLength, true).point,
        const Offset(1536, 443),
      );
      expectPoint(walker1Route.sample(0, true).point, const Offset(820, 785));
      expectPoint(
        walker1Route.sample(walker1Route.totalLength, true).point,
        const Offset(1250, 570),
      );
      expectPoint(walker2Route.sample(0, true).point, const Offset(1150, 681));
      expectPoint(
        walker2Route.sample(walker2Route.totalLength, true).point,
        const Offset(1540, 874),
      );
    });

    test('hướng di chuyển đúng theo đoạn đường đang đi', () {
      // Xe 1 chạy trên C1 (đường chéo xuống-phải): xuôi thì ↘,
      // ngược thì ↖. Xe 2 chạy trên C2: xuôi ↗, ngược ↙.
      expect(
        car1Route.sample(0, true).direction,
        TownTravelDirection.downRight,
      );
      expect(
        car1Route.sample(400, true).direction,
        TownTravelDirection.downRight,
      );
      expect(
        car1Route.sample(400, false).direction,
        TownTravelDirection.upLeft,
      );
      expect(car2Route.sample(0, true).direction, TownTravelDirection.upRight);
      expect(
        car2Route.sample(300, false).direction,
        TownTravelDirection.downLeft,
      );
    });

    test('điểm vỉa hè lệch townSidewalkOffset px sang phía nam đường', () {
      for (final direction in TownTravelDirection.values) {
        final unit = directionUnit(direction);
        final point = const Offset(800, 450);
        final sidewalk = sidewalkPoint(point, unit);
        expect((sidewalk - point).distance, closeTo(townSidewalkOffset, 0.001));
        // Phía nam = y tăng (xuống dưới màn hình).
        expect(sidewalk.dy, greaterThan(point.dy));
      }
    });
  });

  group('hướng và lật: biến thể lớp + lật ngang khớp hướng di chuyển', () {
    test('bảng hướng mặt đo bằng mắt (khóa lại, đừng sửa theo tên file)', () {
      // Xe dr: đầu xe ↘; xe ur: NHÌN TỪ SAU nên đầu xe ↖ (tên "ur"
      // dễ gây nhầm thành ↗ — đây là điểm Claude dặn riêng khi
      // review decode lần 2).
      expect(carVariantFacing['dr'], TownTravelDirection.downRight);
      expect(carVariantFacing['ur'], TownTravelDirection.upLeft);
      // Người dr: mặt ↘; người ur: NHÌN TỪ SAU nên mặt ↗.
      expect(personVariantFacing['dr'], TownTravelDirection.downRight);
      expect(personVariantFacing['ur'], TownTravelDirection.upRight);
    });

    test('xe: mỗi hướng đường chọn đúng biến thể + đúng lật hay không', () {
      for (final model in ['car_01', 'car_02']) {
        for (final direction in TownTravelDirection.values) {
          final choice = carSpriteFor(model, direction);
          final variant = choice.asset.split('_').last.split('.').first;
          final facing = carVariantFacing[variant]!;
          expect(
            effectiveFacing(facing, choice.flipHorizontal),
            direction,
            reason:
                'xe $model đi $direction: chọn ${choice.asset} '
                '(lật=${choice.flipHorizontal}) thì mặt xe quay '
                '${effectiveFacing(facing, choice.flipHorizontal)}',
          );
        }
      }
    });

    test('người: mỗi hướng đường chọn đúng biến thể + đúng lật hay không', () {
      for (final model in ['person_01', 'person_02']) {
        for (final direction in TownTravelDirection.values) {
          for (final frameB in [false, true]) {
            final choice = personSpriteFor(model, direction, frameB);
            final parts = choice.asset
                .split('/')
                .last
                .split('.')
                .first
                .split('_');
            // person_01_dr_a → biến thể là phần thứ 3 (dr/ur).
            final variant = parts[2];
            final facing = personVariantFacing[variant]!;
            expect(
              effectiveFacing(facing, choice.flipHorizontal),
              direction,
              reason:
                  'người $model đi $direction (khung ${frameB ? 'b' : 'a'}): '
                  'chọn ${choice.asset} (lật=${choice.flipHorizontal}) thì '
                  'mặt quay ${effectiveFacing(facing, choice.flipHorizontal)}',
            );
            // Khung bước chân đúng a/b theo frameB.
            expect(parts[3], frameB ? 'b' : 'a');
          }
        }
      }
    });
  });

  group('khung bước chân và sóng tới-lui', () {
    test('walkFrameB đổi khung mỗi 30 px đường đã đi', () {
      expect(walkFrameB(0), isFalse);
      expect(walkFrameB(29), isFalse);
      expect(walkFrameB(30), isTrue);
      expect(walkFrameB(59), isTrue);
      expect(walkFrameB(60), isFalse);
    });

    test('pingPongProgress đi 0..1..0 trong một chu kỳ', () {
      expect(pingPongProgress(0), 0);
      expect(pingPongProgress(0.25), 0.5);
      expect(pingPongProgress(0.5), 1);
      expect(pingPongProgress(0.75), 0.5);
      expect(pingPongProgress(1.0), 0);
      expect(pingPongForward(0.25), isTrue);
      expect(pingPongForward(0.75), isFalse);
    });
  });

  group('tuyến đường không cắt qua công trình (vòng sửa PR #31)', () {
    // Kiểm tra ĐỘC LẬP với vùng đường đã khai báo: test "điểm trên
    // tuyến nằm trong vùng đường" không bắt được lỗi khai báo sai —
    // D2 cũ (880, 70) → (1120, 220) nằm gọn trong vùng đường khai
    // báo cũ nhưng cắt qua khối lều Hội chợ, xe hồng ở t = 0 nằm
    // trên cỏ (990, 90). Test này bắt lỗi đó bằng rect chân công
    // trình đo từ nền thật (`townBuildingFootprints`).
    final routes = <(TownRoute route, bool sidewalk)>[
      (car1Route, false),
      (car2Route, false),
      (walker1Route, true),
      (walker2Route, true),
    ];

    for (final (route, sidewalk) in routes) {
      test('tuyến ${route.waypoints.first} → ${route.waypoints.last}', () {
        expect(
          routeHitsBuilding(route, sidewalk: sidewalk),
          isFalse,
          reason:
              'tuyến cắt qua chân một công trình (xem '
              'townBuildingFootprints)',
        );
      });
    }

    test('hồi quy: D2 cũ cắt qua lều Hội chợ (lỗi PR #31)', () {
      // Tuyến xe 1 với đoạn D2 cũ (880, 70) → (1120, 220) →
      // (1420, 380) → (1600, 470): phải CHẠM lều thì test mới có
      // giá trị — nếu ai đó "sửa" D2 về đoạn thẳng cũ, test này đỏ.
      final oldCar1 = TownRoute(const [
        Offset(0, 480),
        Offset(300, 360),
        Offset(600, 210),
        Offset(880, 70),
        Offset(1120, 220),
        Offset(1420, 380),
        Offset(1600, 470),
      ]);
      expect(routeHitsBuilding(oldCar1, sidewalk: false), isTrue);
    });
  });

  group('vùng bấm: đa giác ô đất', () {
    test('trọng tâm mỗi ô đất nằm trong đúng ô đó', () {
      final all = _townLots();
      for (var i = 0; i < all.length; i++) {
        final c = polygonCentroid(all[i]);
        final hits = [
          for (var j = 0; j < all.length; j++)
            if (lotContains(all[j], c)) j,
        ];
        expect(hits, [i], reason: 'trọng tâm ô $i nằm trong các ô $hits');
      }
    });

    test('ô đất không đè lên điểm nào của đường (xe và vỉa hè)', () {
      final all = _townLots();
      final routes = <(TownRoute, bool)>[
        (car1Route, false),
        (car2Route, false),
        (walker1Route, true),
        (walker2Route, true),
      ];
      for (final (route, sidewalk) in routes) {
        for (var d = 0.0; d <= route.totalLength; d += 5) {
          final sample = route.sample(d, true);
          var p = sample.point;
          if (sidewalk) p = sidewalkPoint(p, sample.legUnit);
          for (var i = 0; i < all.length; i++) {
            // Đỉnh đa giác chạm mép đường thì bỏ qua sai số 8 px.
            if (_nearEdge(all[i], p, 8)) continue;
            expect(
              lotContains(all[i], p),
              isFalse,
              reason: 'điểm đường $p nằm trong ô đất $i',
            );
          }
        }
      }
    });

    test('biển tên nằm trên ô đất của nó', () {
      final all = _townLots();
      for (var i = 0; i < townSignAnchors.length; i++) {
        expect(
          lotContains(all[i], townSignAnchors[i]),
          isTrue,
          reason: 'biển $i (${townSignAnchors[i]}) lệch khỏi ô đất',
        );
      }
      expect(
        lotContains(arenaTownLot, const Offset(arenaTownSignX, arenaTownSignY)),
        isTrue,
        reason: 'biển Đấu trường lệch khỏi ô đất',
      );
    });

    test('Đấu trường: ảnh nằm trong ô đất, biển trên ô đất', () {
      for (final (y, l, r) in arenaTownArtRows) {
        for (final x in [l, r]) {
          // Lấn vào trong 3 px để tránh sai số làm tròn.
          final p = Offset(x + (x == l ? 3 : -3), y - 1);
          expect(lotContains(arenaTownLot, p), isTrue, reason: 'điểm $p');
        }
      }
      // Chân bục (1402, 722) và khung ảnh khớp số của họa sĩ.
      expect(arenaTownLeft + 512 * 0.30, closeTo(1402, 1));
      expect(arenaTownTop + 600 * 0.30, closeTo(722, 1));
      expect(arenaTownWidth, closeTo(1024 * 0.30, 1));
    });

    test(
      'Đài vinh danh: hộp ảnh khớp (1385, 100, 215, 185), biển trong lô',
      () {
        final left = hallOfFameTownLeft + 186 * hallOfFameTownScale;
        final top = hallOfFameTownTop + 42 * hallOfFameTownScale;
        expect(left, closeTo(1385, 0.01));
        expect(top, closeTo(100, 0.01));
        expect(653 * hallOfFameTownScale, closeTo(215, 0.01));
        expect(559 * hallOfFameTownScale, closeTo(185, 1));
        expect(
          lotContains(hallOfFameTownLot, hallOfFameTownSignAnchor),
          isTrue,
        );
      },
    );

    test('công trình nằm trong đúng ô đất của nó', () {
      final all = _townLots();
      expect(lotContains(all[2], const Offset(725, 165)), isTrue); // tháp
      expect(lotContains(all[4], const Offset(1200, 100)), isTrue); // lều
      expect(lotContains(all[3], const Offset(640, 650)), isTrue);
      expect(lotContains(all[3], const Offset(820, 640)), isTrue);
      expect(lotContains(all[5], const Offset(192, 667)), isTrue); // nhà hồng
    });

    test('vòng quay ngựa gỗ và mặt đường không thuộc ô nào', () {
      for (final p in const [Offset(1400, 250), Offset(1150, 250)]) {
        for (final lot in _townLots()) {
          if (lot == hallOfFameTownLot && p.dx > 1300 && p.dy < 345) {
            continue; // vòng quay chính là lô Đài vinh danh
          }
          expect(lotContains(lot, p), isFalse, reason: '$p');
        }
      }
    });
  });
}
