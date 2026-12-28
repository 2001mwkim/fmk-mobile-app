import 'dart:math' as math;
import 'dart:ui';

/// 트랙 외곽선을 따라가는 보간(2026-12).
///
/// 차량 좌표는 0.5초 간격이라 두 점을 직선으로 이으면 코너를 가로질러 보인다.
/// 두 점을 외곽선(F1 아카이브 1랩 궤적, 차량 좌표와 같은 좌표계·≈0.1m) 위의
/// "달린 거리"로 바꿔 그 사이를 트랙을 따라 옮기고, 궤적에서 벗어난 만큼(레이싱
/// 라인 차이)은 벡터로 따로 보간해 더한다 — 그래서 양 끝점은 받은 좌표 그대로다.
/// 서버·요청 수는 그대로다. 웹 `lib/live/trackPath.ts` 와 같은 규칙이니 함께 고칠 것.
class TrackAnchor {
  const TrackAnchor(this.s, this.offset);

  /// 출발선(외곽선 첫 점)부터 달린 거리.
  final double s;

  /// 궤적 위 가장 가까운 점에서 실제 좌표까지의 벡터.
  final Offset offset;
}

class TrackPath {
  TrackPath._(this._points, this._starts) : length = _starts.last;

  /// 궤적에서 이보다 멀면(피트레인·런오프·좌표 튐) 직선 보간한다. 25m.
  static const double offTrackLimit = 250;

  final List<Offset> _points;
  final List<double> _starts;
  final double length;

  /// 닫힌 고리로 다룬다(마지막 점 → 첫 점 구간 포함). 만들 수 없으면 null.
  static TrackPath? tryBuild(List<Offset> points) {
    if (points.length < 3) return null;
    final starts = List<double>.filled(points.length + 1, 0);
    for (var i = 0; i < points.length; i++) {
      final next = points[(i + 1) % points.length];
      starts[i + 1] = starts[i] + (next - points[i]).distance;
    }
    if (!(starts.last > 0)) return null;
    return TrackPath._(points, starts);
  }

  Offset pointAt(double s) {
    final wrapped = ((s % length) + length) % length;
    var lo = 0, hi = _points.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= wrapped) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    final span = _starts[lo + 1] - _starts[lo];
    final k = span > 0 ? (wrapped - _starts[lo]) / span : 0.0;
    return Offset.lerp(_points[lo], _points[(lo + 1) % _points.length], k)!;
  }

  TrackAnchor anchor(Offset p) {
    var best = double.infinity;
    var bestS = 0.0;
    var bestPoint = _points.first;
    for (var i = 0; i < _points.length; i++) {
      final a = _points[i];
      final d = _points[(i + 1) % _points.length] - a;
      final lenSq = d.distanceSquared;
      final k = lenSq > 0
          ? (((p.dx - a.dx) * d.dx + (p.dy - a.dy) * d.dy) / lenSq).clamp(
              0.0,
              1.0,
            )
          : 0.0;
      final q = a + d * k;
      final distSq = (p - q).distanceSquared;
      if (distSq < best) {
        best = distSq;
        bestS = _starts[i] + math.sqrt(lenSq) * k;
        bestPoint = q;
      }
    }
    return TrackAnchor(bestS, p - bestPoint);
  }

  /// 두 좌표 사이 k(0~1) 지점. 둘 다 트랙 위면 트랙을 따라, 아니면 직선으로.
  /// 0.5초에 반 바퀴를 넘게 움직일 수는 없으므로 진행 방향은 짧은 쪽으로 잡는다.
  Offset interpolate(
    Offset from,
    Offset to,
    TrackAnchor a,
    TrackAnchor b,
    double k,
  ) {
    if (a.offset.distance > offTrackLimit ||
        b.offset.distance > offTrackLimit) {
      return Offset.lerp(from, to, k)!;
    }
    var ds = b.s - a.s;
    if (ds > length / 2) {
      ds -= length;
    } else if (ds < -length / 2) {
      ds += length;
    }
    return pointAt(a.s + ds * k) + Offset.lerp(a.offset, b.offset, k)!;
  }
}
