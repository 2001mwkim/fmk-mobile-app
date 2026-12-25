import 'news_item.dart';

/// 제네시스 팔로우 — collector `/genesis.json`(자매 저장소 `scripts/genesis-follow.ts`,
/// 원본은 `data/wec.json`)의 앱 쪽 모델. 수동 동기화 관계다.
///
/// 앱은 F1 앱이라 WEC 전체를 다루지 않는다: 일정 9라운드와 제네시스 두 대의 결과,
/// 팀 소식만 받는다(2026-12 기획 — 라이브 없음).
class WecDriver {
  const WecDriver({required this.nameKo, this.nameEn = ''});

  final String nameKo;
  final String nameEn;
}

class WecCar {
  const WecCar({required this.number, this.drivers = const []});

  final String number;
  final List<WecDriver> drivers;
}

class WecCarResult {
  const WecCarResult({required this.car, this.position, this.note});

  final String car;

  /// 클래스(하이퍼카) 순위. 완주하지 못했으면 null.
  final int? position;
  final String? note;

  /// '#17 7위' / '#19 리타이어'.
  String get label =>
      '#$car ${position != null ? '$position위' : (note ?? '완주 실패')}';
}

class WecRound {
  const WecRound({
    required this.id,
    required this.round,
    required this.nameKo,
    required this.startDate,
    required this.endDate,
    this.circuitKo = '',
    this.countryKo = '',
    this.raceStart,
    this.results = const [],
  });

  final String id;
  final int round;
  final String nameKo;
  final String circuitKo;
  final String countryKo;

  /// 주말 첫날·마지막 날. **서킷 현지 달력 날짜**라 시간대 변환을 하지 않는다
  /// (UTC 자정으로 들고 있지만 연·월·일만 읽을 것).
  final DateTime startDate;
  final DateTime endDate;

  /// 레이스 시작(절대 시각). 발표 전엔 null — 화면은 날짜만 보여준다.
  final DateTime? raceStart;
  final List<WecCarResult> results;

  bool get hasResults => results.isNotEmpty;

  /// '3.25~27', 달이 넘어가면 '6.30~7.2'.
  String get dateLabel {
    final from = '${startDate.month}.${startDate.day}';
    if (startDate.month == endDate.month) {
      return startDate.day == endDate.day ? from : '$from~${endDate.day}';
    }
    return '$from~${endDate.month}.${endDate.day}';
  }

  /// 주말이 지났는지. 날짜가 서킷 현지 기준이라 시차를 감안해 마지막 날 다음 날
  /// 정오(UTC)까지는 '진행 중'으로 둔다 — 미국 라운드가 한국 날짜로는 하루 늦게 끝난다.
  bool isOver(DateTime now) =>
      now.toUtc().isAfter(endDate.add(const Duration(hours: 36)));

  /// 주말 첫날까지 남은 날 수(오늘이면 0, 지났으면 음수).
  int daysUntil(DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    return startDate.difference(today).inDays;
  }
}

class GenesisTeam {
  const GenesisTeam({
    required this.nameKo,
    this.nameEn = '',
    this.carName = '',
    this.classKo = '',
    this.cars = const [],
  });

  final String nameKo;
  final String nameEn;
  final String carName;
  final String classKo;
  final List<WecCar> cars;
}

class GenesisFollowData {
  const GenesisFollowData({
    required this.season,
    required this.team,
    required this.rounds,
    this.seriesKo = 'WEC',
    this.news = const [],
  });

  final int season;
  final String seriesKo;
  final GenesisTeam team;

  /// 날짜순.
  final List<WecRound> rounds;

  /// 최신순. 번들 사본에는 없다(서버 응답에만 있음).
  final List<NewsItem> news;

  /// 아직 끝나지 않은 가장 가까운 라운드. 시즌이 끝났으면 null.
  WecRound? nextRound(DateTime now) =>
      rounds.where((r) => !r.isOver(now)).firstOrNull;

  /// 결과가 들어온 가장 최근 라운드.
  WecRound? get latestResultRound =>
      rounds.where((r) => r.hasResults).lastOrNull;

  /// 서버 JSON(또는 번들 사본) 해석. 깨진 라운드·차량은 그 항목만 버리고,
  /// 쓸 수 있는 라운드가 하나도 없으면 null.
  static GenesisFollowData? tryParse(Object? json) {
    if (json is! Map) return null;
    final season = json['season'];
    final team = json['team'];
    if (season is! int || team is! Map) return null;
    final teamName = _string(team['nameKo']);
    if (teamName == null) return null;

    final cars = <WecCar>[];
    for (final raw in _list(team['cars'])) {
      if (raw is! Map) continue;
      final number = _string(raw['number']);
      if (number == null) continue;
      cars.add(
        WecCar(
          number: number,
          drivers: [
            for (final d in _list(raw['drivers']))
              if (d is Map && _string(d['nameKo']) != null)
                WecDriver(
                  nameKo: _string(d['nameKo'])!,
                  nameEn: _string(d['nameEn']) ?? '',
                ),
          ],
        ),
      );
    }

    final rounds = <WecRound>[];
    for (final raw in _list(json['rounds'])) {
      final round = _round(raw);
      if (round != null) rounds.add(round);
    }
    if (rounds.isEmpty) return null;
    rounds.sort((a, b) => a.startDate.compareTo(b.startDate));

    final news = <NewsItem>[];
    for (final raw in _list(json['news'])) {
      if (raw is! Map) continue;
      final item = NewsItem.fromJson(raw.cast<String, dynamic>());
      if (item != null) news.add(item);
    }
    news.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));

    return GenesisFollowData(
      season: season,
      seriesKo: _string(json['seriesKo']) ?? 'WEC',
      team: GenesisTeam(
        nameKo: teamName,
        nameEn: _string(team['nameEn']) ?? '',
        carName: _string(team['carName']) ?? '',
        classKo: _string(team['classKo']) ?? '',
        cars: cars,
      ),
      rounds: rounds,
      news: news,
    );
  }

  static WecRound? _round(Object? raw) {
    if (raw is! Map) return null;
    final id = _string(raw['id']);
    final name = _string(raw['nameKo']);
    final number = raw['round'];
    final start = _date(raw['startDate']);
    final end = _date(raw['endDate']);
    if (id == null || name == null || number is! int) return null;
    if (start == null || end == null || end.isBefore(start)) return null;
    final raceStart = _string(raw['raceStart']);
    return WecRound(
      id: id,
      round: number,
      nameKo: name,
      circuitKo: _string(raw['circuitKo']) ?? '',
      countryKo: _string(raw['countryKo']) ?? '',
      startDate: start,
      endDate: end,
      raceStart: raceStart == null ? null : DateTime.tryParse(raceStart),
      results: [
        for (final r in _list(raw['results']))
          if (r is Map && _string(r['car']) != null)
            WecCarResult(
              car: _string(r['car'])!,
              position: r['position'] is int ? r['position'] as int : null,
              note: _string(r['note']),
            ),
      ],
    );
  }

  static List<Object?> _list(Object? value) => value is List ? value : const [];

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 'YYYY-MM-DD' → UTC 자정(달력 날짜로만 쓴다).
  static DateTime? _date(Object? value) {
    final text = _string(value);
    if (text == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (m == null) return null;
    return DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
}
