import 'news_item.dart';

/// WEC 팔로우 — collector `/wec.json`(자매 저장소 `scripts/wec-follow.ts`)의 앱 쪽
/// 모델. 수동 동기화 관계다. 파일·클래스 이름의 'genesis' 는 제네시스 두 대만 보여주던
/// 첫 버전(2026-12-25)의 흔적이고, 2026-12-27 에 WEC 하이퍼카 전체로 넓혔다.
///
/// 라이브는 없다. 일정은 사람이 채우고, 전체 엔트리·라운드 결과·순위는 서버가 영문
/// 위키백과에서 받아 검증한 것이다 — 그래서 화면에 [WecSource] 를 적는다(CC BY-SA).
/// 하이퍼카 클래스만 다룬다(LMGT3 제외).
class WecDriver {
  const WecDriver({required this.nameKo, this.nameEn = '', this.short = ''});

  /// 한글 표기. 서버 사전에 없는 드라이버는 빈 문자열이다 — 화면은 [name] 을 쓴다.
  final String nameKo;
  final String nameEn;

  /// 서버가 주는 짧은 표기(성). 옛 서버·번들 사본엔 없다.
  final String short;

  String get name => nameKo.isNotEmpty ? nameKo : nameEn;

  /// 세 명을 한 줄에 적는 자리(드라이버 순위)에 쓰는 이름. 서버 값이 없으면 마지막
  /// 낱말 — 성이 앞에 오는 이름은 서버의 `driverShortKo` 가 바로잡는다.
  String get shortName =>
      short.isNotEmpty ? short : name.trim().split(RegExp(r'\s+')).last;
}

class WecManufacturer {
  const WecManufacturer({
    required this.id,
    required this.nameKo,
    this.nameEn = '',
  });

  final String id;
  final String nameKo;
  final String nameEn;
}

/// 시즌 엔트리의 차 한 대.
class WecEntry {
  const WecEntry({
    required this.number,
    this.entrant = '',
    this.car = '',
    this.manufacturerId,
    this.drivers = const [],
  });

  final String number;
  final String entrant;
  final String car;
  final String? manufacturerId;

  /// 발표된 드라이버만(미정 자리는 없다).
  final List<WecDriver> drivers;
}

/// 라운드 결과의 한 줄(하이퍼카 클래스).
class WecClassifiedCar {
  const WecClassifiedCar({
    required this.number,
    this.position,
    this.status,
    this.entrant = '',
    this.car = '',
    this.manufacturerId,
    this.drivers = const [],
    this.laps,
    this.time = '',
  });

  final String number;

  /// 클래스 순위. 완주로 분류되지 않았으면 null 이고 [status] 에 사유 코드가 온다.
  final int? position;

  /// 'DNF' | 'NC' | 'DSQ' | 'DNS'.
  final String? status;
  final String entrant;
  final String car;
  final String? manufacturerId;
  final List<WecDriver> drivers;
  final int? laps;

  /// 1위는 총 시간, 그 뒤는 격차('+1.969', '+1 Lap')나 리타이어 사유(영문 원문).
  final String time;

  String get positionLabel => position?.toString() ?? (status ?? 'NC');
}

class WecManufacturerStanding {
  const WecManufacturerStanding({
    required this.position,
    required this.nameEn,
    required this.points,
    this.nameKo = '',
    this.manufacturerId,
  });

  final int position;
  final String? manufacturerId;
  final String nameEn;
  final String nameKo;
  final num points;

  String get name => nameKo.isNotEmpty ? nameKo : nameEn;
}

/// 드라이버 순위의 한 줄. WEC 는 한 차의 세 명이 같은 순위·포인트라 [drivers] 로 묶는다.
class WecCrewStanding {
  const WecCrewStanding({
    required this.position,
    required this.drivers,
    required this.points,
    this.entrant = '',
    this.manufacturerId,
  });

  final int position;
  final List<WecDriver> drivers;
  final String entrant;
  final String? manufacturerId;
  final num points;
}

class WecStandings {
  const WecStandings({
    required this.season,
    this.manufacturers = const [],
    this.crews = const [],
  });

  /// 개막 전에는 지난 시즌 최종 순위가 온다 — 일정 시즌과 다를 수 있다.
  final int season;
  final List<WecManufacturerStanding> manufacturers;
  final List<WecCrewStanding> crews;
}

/// 결과·순위의 출처(위키백과). 화면 아래에 적는다.
class WecSource {
  const WecSource({required this.name, this.license = '', this.url = ''});

  final String name;
  final String license;
  final String url;

  String get label => license.isEmpty ? name : '$name ($license)';
}

/// '115', '97.5' — 르망은 절반 포인트가 나올 수 있다.
String wecPointsLabel(num points) =>
    points == points.roundToDouble() ? points.round().toString() : '$points';

class WecCar {
  const WecCar({required this.number, this.drivers = const []});

  final String number;
  final List<WecDriver> drivers;
}

class WecCarResult {
  const WecCarResult({
    required this.car,
    this.position,
    this.note,
    this.status,
  });

  final String car;

  /// 클래스(하이퍼카) 순위. 완주하지 못했으면 null.
  final int? position;
  final String? note;

  /// 완주로 분류되지 않은 사유 코드('DNF'|'NC'|'DSQ'|'DNS'). 전체 결과에서 뽑았을 때만
  /// 있다 — 서버가 제네시스 두 대만 따로 준 값에는 없다.
  final String? status;

  /// '#17 7위' / '#19 리타이어'.
  String get label =>
      '#$car ${position != null ? '$position위' : (note ?? '완주 실패')}';
}

/// 같은 대회의 지난 우승(하이퍼카). 서버의 `rounds[].previousWinner`.
class WecPreviousWinner {
  const WecPreviousWinner({
    required this.season,
    required this.number,
    this.entrant = '',
    this.manufacturerId,
    this.drivers = const [],
  });

  final int season;
  final String number;
  final String entrant;
  final String? manufacturerId;
  final List<WecDriver> drivers;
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
    this.classification = const [],
    this.previousWinner,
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

  /// 팔로우 팀 두 대의 클래스 순위(홈 카드 한 줄용).
  final List<WecCarResult> results;

  /// 하이퍼카 전체 결과. 서버가 아직 받지 못했으면 비어 있다.
  final List<WecClassifiedCar> classification;

  /// 지난해 같은 대회의 우승 차. 지난해 열리지 않았거나 옛 서버·번들이면 null.
  final WecPreviousWinner? previousWinner;

  bool get hasResults => results.isNotEmpty;

  WecClassifiedCar? get winner =>
      classification.where((c) => c.position == 1).firstOrNull;

  /// [manufacturerId] 차량들의 성적(홈 카드·일정 줄의 '#17 7위').
  ///
  /// 전체 결과가 있으면 거기서 뽑는다. 없으면 서버가 팔로우 팀(제네시스) 두 대만 따로
  /// 준 [results] 를 쓰는데, 그건 [isDefaultTeam] 일 때만 맞는 값이다.
  List<WecCarResult> teamResults(
    String? manufacturerId, {
    required bool isDefaultTeam,
  }) {
    if (classification.isEmpty || manufacturerId == null) {
      return isDefaultTeam ? results : const [];
    }
    return [
      for (final car in classification)
        if (car.manufacturerId == manufacturerId)
          WecCarResult(
            car: car.number,
            position: car.position,
            // 전체 결과 표는 DSQ/NC 를 구분해 보여주므로 요약도 같은 말을 쓴다.
            note: car.position == null ? _statusKo(car.status) : null,
            status: car.position == null ? car.status : null,
          ),
    ];
  }

  static String _statusKo(String? status) => switch (status) {
    'DSQ' => '실격',
    'NC' => '완주 미인정',
    'DNS' => '미출발',
    _ => '리타이어',
  };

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
    this.manufacturers = const [],
    this.entries = const [],
    this.standings,
    this.source,
  });

  final int season;
  final String seriesKo;
  final GenesisTeam team;

  /// 날짜순.
  final List<WecRound> rounds;

  /// 최신순. 번들 사본에는 없다(서버 응답에만 있음).
  final List<NewsItem> news;

  final List<WecManufacturer> manufacturers;

  /// 하이퍼카 전체 엔트리.
  final List<WecEntry> entries;
  final WecStandings? standings;
  final WecSource? source;

  /// 기본 팀(제네시스)의 제조사 id. 사용자가 MY WEC TEAM 을 따로 고르지 않았을 때
  /// 강조할 줄 — 고른 값은 `GenesisFollowController.myTeamId` 가 갖고 있다.
  String? get followedManufacturerId {
    final team = this.team.nameEn.toLowerCase();
    return manufacturers
        .where(
          (m) => m.nameEn.isNotEmpty && team.contains(m.nameEn.toLowerCase()),
        )
        .firstOrNull
        ?.id;
  }

  /// MY WEC TEAM 으로 고를 수 있는 제조사: 이번 시즌 엔트리에 차가 있는 곳만
  /// (엔트리가 아직 없으면 전부).
  List<WecManufacturer> get selectableManufacturers {
    final racing = entries.map((e) => e.manufacturerId).toSet();
    final list = manufacturers.where((m) => racing.contains(m.id)).toList();
    return list.isEmpty ? manufacturers : list;
  }

  String manufacturerName(String? id) =>
      manufacturers.where((m) => m.id == id).firstOrNull?.nameKo ?? '';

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

    final manufacturers = [
      for (final m in _list(json['manufacturers']))
        if (m is Map && _string(m['id']) != null)
          WecManufacturer(
            id: _string(m['id'])!,
            nameKo: _string(m['nameKo']) ?? _string(m['nameEn']) ?? '',
            nameEn: _string(m['nameEn']) ?? '',
          ),
    ];
    final entries = [
      for (final e in _list(json['entries']))
        if (e is Map && _string(e['number']) != null)
          WecEntry(
            number: _string(e['number'])!,
            entrant: _string(e['entrant']) ?? '',
            car: _string(e['car']) ?? '',
            manufacturerId: _string(e['manufacturerId']),
            drivers: _drivers(e['drivers']),
          ),
    ];
    final source = json['source'];

    return GenesisFollowData(
      manufacturers: manufacturers,
      entries: entries,
      standings: _standings(json['standings']),
      source: source is Map && _string(source['name']) != null
          ? WecSource(
              name: _string(source['name'])!,
              license: _string(source['license']) ?? '',
              url: _string(source['url']) ?? '',
            )
          : null,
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
    final previous = raw['previousWinner'];
    return WecRound(
      previousWinner:
          previous is Map &&
              previous['season'] is int &&
              _string(previous['number']) != null
          ? WecPreviousWinner(
              season: previous['season'] as int,
              number: _string(previous['number'])!,
              entrant: _string(previous['entrant']) ?? '',
              manufacturerId: _string(previous['manufacturerId']),
              drivers: _drivers(previous['drivers']),
            )
          : null,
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
      classification: [
        for (final c in _list(raw['classification']))
          if (c is Map && _string(c['number']) != null)
            WecClassifiedCar(
              number: _string(c['number'])!,
              position: c['position'] is int ? c['position'] as int : null,
              status: _string(c['status']),
              entrant: _string(c['entrant']) ?? '',
              car: _string(c['car']) ?? '',
              manufacturerId: _string(c['manufacturerId']),
              drivers: _drivers(c['drivers']),
              laps: c['laps'] is int ? c['laps'] as int : null,
              time: _string(c['time']) ?? '',
            ),
      ],
    );
  }

  /// 이름이 하나라도 있는 드라이버만(한글이 없으면 영문으로 보여준다).
  static List<WecDriver> _drivers(Object? raw) => [
    for (final d in _list(raw))
      if (d is Map &&
          (_string(d['nameKo']) != null || _string(d['nameEn']) != null))
        WecDriver(
          nameKo: _string(d['nameKo']) ?? '',
          nameEn: _string(d['nameEn']) ?? '',
          short: _string(d['short']) ?? '',
        ),
  ];

  static WecStandings? _standings(Object? raw) {
    if (raw is! Map || raw['season'] is! int) return null;
    final manufacturers = [
      for (final m in _list(raw['manufacturers']))
        if (m is Map &&
            m['position'] is int &&
            m['points'] is num &&
            _string(m['nameEn']) != null)
          WecManufacturerStanding(
            position: m['position'] as int,
            manufacturerId: _string(m['manufacturerId']),
            nameEn: _string(m['nameEn'])!,
            nameKo: _string(m['nameKo']) ?? '',
            points: m['points'] as num,
          ),
    ];
    // 서버는 드라이버마다 한 줄을 준다 — 순위·팀·포인트가 같은 이웃을 한 차로 묶는다.
    final crews = <WecCrewStanding>[];
    for (final d in _list(raw['drivers'])) {
      if (d is! Map || d['position'] is! int || d['points'] is! num) continue;
      final driver = _drivers([d]).firstOrNull;
      if (driver == null) continue;
      final position = d['position'] as int;
      final points = d['points'] as num;
      final entrant = _string(d['entrant']) ?? '';
      final last = crews.lastOrNull;
      if (last != null &&
          last.position == position &&
          last.points == points &&
          last.entrant == entrant) {
        last.drivers.add(driver);
      } else {
        crews.add(
          WecCrewStanding(
            position: position,
            drivers: [driver],
            entrant: entrant,
            manufacturerId: _string(d['manufacturerId']),
            points: points,
          ),
        );
      }
    }
    if (manufacturers.isEmpty && crews.isEmpty) return null;
    return WecStandings(
      season: raw['season'] as int,
      manufacturers: manufacturers,
      crews: crews,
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
