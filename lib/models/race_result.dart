class RaceResultEntry {
  const RaceResultEntry({
    required this.position,
    required this.positionLabel,
    required this.driverKo,
    required this.driverEn,
    required this.teamKo,
    required this.teamEn,
    required this.points,
    this.time,
    this.gap,
    this.gridPosition,
    this.gridLabel,
    this.gridPenalty,
  });

  final int position;
  final String positionLabel;
  final String driverKo;
  final String driverEn;
  final String teamKo;
  final String teamEn;
  final num points;
  final String? time;
  final String? gap;

  /// 실제 출발 그리드(페널티 반영 뒤, 레이스·스프린트 줄에만). 피트레인 출발처럼
  /// 숫자가 없으면 null 이고 [gridLabel] 에 글자('PL')가 온다. 예전 서버 응답엔 없다.
  final int? gridPosition;
  final String? gridLabel;

  /// 그리드 페널티 — 강등 칸 수('3') 또는 'SFB'(최후미 출발). 없으면 null.
  final String? gridPenalty;

  /// 출발 그리드 대비 올라간 자리 수(숫자 순위로 완주한 경우만). 내려갔으면 음수.
  int? get positionsGained =>
      gridPosition != null && int.tryParse(positionLabel) != null
      ? gridPosition! - position
      : null;

  /// 결과 표의 팀 이름 아래에 붙이는 출발 정보('그리드 7 ▲5'). 없으면 null.
  String? get gridSummary {
    if (gridPosition == null && gridLabel == null) return null;
    final start = gridPosition != null
        ? '그리드 $gridPosition'
        : (gridLabel == 'PL' ? '피트레인 출발' : '그리드 $gridLabel');
    final gained = positionsGained;
    final move = gained == null || gained == 0
        ? ''
        : (gained > 0 ? ' ▲$gained' : ' ▼${-gained}');
    final penalty = gridPenalty == null
        ? ''
        : (gridPenalty == 'SFB' ? ' · 최후미 강등' : ' · $gridPenalty칸 강등');
    return '$start$move$penalty';
  }

  RaceResultEntry copyWith({String? teamKo, String? teamEn, num? points}) =>
      RaceResultEntry(
        position: position,
        positionLabel: positionLabel,
        driverKo: driverKo,
        driverEn: driverEn,
        teamKo: teamKo ?? this.teamKo,
        teamEn: teamEn ?? this.teamEn,
        points: points ?? this.points,
        time: time,
        gap: gap,
        gridPosition: gridPosition,
        gridLabel: gridLabel,
        gridPenalty: gridPenalty,
      );

  /// 서버 /api/race-results JSON 파싱. 필수 필드가 깨져 있으면 null(항목 skip).
  /// 서버가 주는 driverNumber/driverCode/timeOrStatus 등 추가 필드는 무시한다.
  static RaceResultEntry? fromJson(Map<String, dynamic> json) {
    final position = json['position'];
    final driverKo = json['driverKo'];
    final points = json['points'];
    if (position is! int ||
        driverKo is! String ||
        driverKo.isEmpty ||
        points is! num) {
      return null;
    }
    return RaceResultEntry(
      position: position,
      positionLabel: json['positionLabel'] is String
          ? json['positionLabel'] as String
          : '$position',
      driverKo: driverKo,
      driverEn: json['driverEn'] is String ? json['driverEn'] as String : '',
      teamKo: json['teamKo'] is String ? json['teamKo'] as String : '',
      teamEn: json['teamEn'] is String ? json['teamEn'] as String : '',
      points: points,
      time: json['time'] is String ? json['time'] as String : null,
      gap: json['gap'] is String ? json['gap'] as String : null,
      gridPosition: json['gridPosition'] is int
          ? json['gridPosition'] as int
          : null,
      gridLabel: json['gridLabel'] is String
          ? json['gridLabel'] as String
          : null,
      gridPenalty: json['gridPenalty'] is String
          ? json['gridPenalty'] as String
          : null,
    );
  }
}
