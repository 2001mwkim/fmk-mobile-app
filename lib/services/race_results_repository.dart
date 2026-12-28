import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/driver_team_assignments.dart';
import '../data/races.dart';
import '../data/season.dart';
import '../models/race.dart';
import '../models/race_extras.dart';
import '../models/race_result.dart';
import 'error_reporting.dart';
import 'api_origin.dart';

/// 결과 요청 타임아웃(순위/뉴스와 동일 — 화면 응답성 우선).
const Duration kRaceResultsFetchTimeout = Duration(seconds: 8);

/// 결과 캐시 수명. 6시간 — 서버가 F1DB 를 6시간마다 확인하므로 더 자주 물어도 얻는 게 없다.
/// 30분이던 때는 iOS 가 앱을 켤 때마다(위젯 브리지의 최근 결과 확인) Vercel 을
/// 불러 무료 한도를 갉아먹었다(2026-12-27, '외부 비용 제약').
const Duration kRaceResultsCacheTtl = Duration(hours: 6);

/// 서버에서 받은 한 그랑프리의 레이스 결과.
class RaceResultData {
  const RaceResultData({
    required this.status,
    required this.entries,
    this.fastestLap,
    this.driverOfTheDay,
  });

  /// 레이스 세션에만 붙는 부가 기록(서버가 주면).
  final RaceHighlight? fastestLap;
  final RaceHighlight? driverOfTheDay;

  /// 'official'(공식 결과) 또는 'provisional'(잠정 결과).
  final String status;
  final List<RaceResultEntry> entries;

  bool get isOfficial => status == 'official';
}

/// 한 세션(FP1~레이스)의 결과 — GP 상세의 세션 선택 탭용.
class SessionResultData {
  const SessionResultData({required this.sessionType, required this.data});

  /// 서버 계약의 세션 타입: FP1/FP2/FP3/SPRINT_QUALIFYING/SPRINT/QUALIFYING/RACE.
  final String sessionType;
  final RaceResultData data;
}

/// 서버 sessionType → 한글 표시 라벨(GP 상세 탭 · 최근 결과 카드 공용).
String raceSessionTypeLabel(String type) => switch (type) {
  'FP1' => 'FP1',
  'FP2' => 'FP2',
  'FP3' => 'FP3',
  'SPRINT_QUALIFYING' => '스프린트 퀄리파잉',
  'SPRINT' => '스프린트',
  'QUALIFYING' => '퀄리파잉',
  _ => '레이스',
};

/// 가장 최근에 결과가 존재하는 레이스(홈 "최근 레이스 결과" 카드용).
class LatestRaceResult {
  const LatestRaceResult({
    required this.raceId,
    required this.data,
    this.sessionType = 'RACE',
  });

  final String raceId;
  final RaceResultData data;
  final String sessionType;
}

/// 상세 화면에서 공용으로 쓰는 시즌 전체 결과.
///
/// [raceResultsByRaceId]는 최근 경기/시즌 요약에 표시할 레이스 결과이고,
/// [championshipResultsByRaceId]는 스프린트 포인트까지 합친 순위 흐름 계산용이다.
class SeasonRaceResults {
  const SeasonRaceResults({
    required this.raceResultsByRaceId,
    required this.championshipResultsByRaceId,
    this.qualifyingResultsByRaceId = const {},
  });

  final Map<String, List<RaceResultEntry>> raceResultsByRaceId;
  final Map<String, List<RaceResultEntry>> championshipResultsByRaceId;

  /// 본 퀄리파잉(스프린트 퀄리 제외) 결과. 상세 화면의 팀메이트 퀄리
  /// 맞대결용 — 구버전 응답처럼 세션이 없으면 비어 있고, 화면은 그 줄을 숨긴다.
  final Map<String, List<RaceResultEntry>> qualifyingResultsByRaceId;
}

/// 레이스 결과 공급 계층.
///
/// 서버(F1DB 주기 갱신 → Railway `/race-results.json` → Vercel
/// `/api/race-results`)에서 그랑프리별 결과를 받아온다. **실패/미존재 시
/// null** — 화면은 번들된 정적 결과가 있으면 그걸, 없으면 "결과 데이터
/// 준비 중" 카드를 유지한다(크래시 없음).
///
/// 조회 키는 round 가 아니라 raceId 를 쓴다 — 취소 GP 때문에 F1DB 라운드
/// 번호와 앱 라운드 번호가 어긋날 수 있어서(서버가 circuitId 로 조인해
/// 앱과 같은 raceId 를 내려준다).
abstract class RaceResultsRepository {
  Future<RaceResultData?> fetchResult({required String raceId, int? season});

  /// 해당 GP의 세션별 결과(주말 진행 순서). 실패/미존재면 null.
  /// 구버전 응답(sessions 없음)은 레이스 결과 1개짜리 목록으로 정규화된다.
  Future<List<SessionResultData>?> fetchSessionResults({
    required String raceId,
    int? season,
  });

  /// 가장 최근 결과가 있는 레이스 1개(홈 카드용). 없거나 실패하면 null.
  Future<LatestRaceResult?> fetchLatest({int? season});

  /// 완료된 모든 라운드의 결과. 상세 페이지의 최근 결과와 순위 흐름용.
  Future<SeasonRaceResults?> fetchSeasonResults({int? season});
}

/// 서킷의 지난 기록을 줄 수 있는 공급자(실서버 구현만 — 테스트용 가짜는 구현하지 않아도 된다).
abstract class CircuitHistorySource {
  Future<CircuitHistory?> fetchCircuitHistory({required String raceId});
}

/// 응답의 `circuitHistory` 에서 [raceId] 항목을 꺼낸다. 예전 서버 응답이면 null.
CircuitHistory? parseCircuitHistoryJson(String body, {required String raceId}) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['circuitHistory'] is! Map) return null;
    return CircuitHistory.fromJson((decoded['circuitHistory'] as Map)[raceId]);
  } catch (_) {
    return null;
  }
}

/// 결과를 기다리는 그랑프리에만 쓰는 짧은 캐시 수명([awaitingRaceResult]).
const Duration kRaceResultsAwaitingTtl = Duration(minutes: 30);

/// 레이스가 일정상 끝난 지 3일이 안 됐는지 — 결과가 곧 올라올(또는 막 올라온) 그랑프리.
bool awaitingRaceResult(Race? race, [DateTime? now]) {
  if (race == null) return false;
  final session = race.sessions.where((s) => s.id == 'race').firstOrNull;
  if (session == null) return false;
  final sinceEnd = (now ?? DateTime.now()).difference(
    getSessionEndDate(race, session),
  );
  return !sinceEnd.isNegative && sinceEnd < const Duration(days: 3);
}

/// 실서버 구현(앱 기본값). origin 은 뉴스/순위와 같은 Vercel 도메인
/// ([kNewsApiBaseUrl] 공용 — `--dart-define=NEWS_API_BASE_URL` 로 재정의).
class HttpRaceResultsRepository
    implements RaceResultsRepository, CircuitHistorySource {
  const HttpRaceResultsRepository({
    this.baseUrl = kNewsApiBaseUrl,
    this.client,
  });

  final String baseUrl;

  /// 테스트 주입용 클라이언트(없으면 매 요청마다 생성/정리).
  final http.Client? client;

  static const _cacheBodyKey = 'race_results_api_cache_body_v1';
  static const _cacheTimeKey = 'race_results_api_cache_time_v1';
  static String? _memoryBody;
  static DateTime? _memoryFetchedAt;
  static int? _memorySeason;
  static final Map<int, Future<String?>> _sharedLoads = {};

  @override
  Future<RaceResultData?> fetchResult({
    required String raceId,
    int? season,
  }) async {
    // 시즌을 따로 주지 않으면 그랑프리가 속한 시즌으로 묻는다(지난 시즌 GP 상세).
    final known = getRaceById(raceId);
    season ??= known == null ? resultsSeason() : raceSeason(known);
    if (client == null && baseUrl == kNewsApiBaseUrl) {
      final body = await _loadSharedBody(season);
      return body == null ? null : parseRaceResultJson(body, raceId: raceId);
    }
    final httpClient = client ?? http.Client();
    try {
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/race-results',
        queryParameters: {'season': '$season', 'raceId': raceId},
      );
      final response = await httpClient
          .get(uri)
          .timeout(kRaceResultsFetchTimeout);
      if (response.statusCode != 200) return null;
      // JSON 은 UTF-8 (RFC 8259) — 한글 이름 깨짐 방지(뉴스와 동일 규칙).
      return parseRaceResultJson(
        utf8.decode(response.bodyBytes),
        raceId: raceId,
      );
    } catch (_) {
      // 네트워크/타임아웃/파싱 오류 → null(기존 카드 유지).
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  @override
  Future<List<SessionResultData>?> fetchSessionResults({
    required String raceId,
    int? season,
  }) async {
    // 시즌을 따로 주지 않으면 그랑프리가 속한 시즌으로 묻는다(지난 시즌 GP 상세).
    final known = getRaceById(raceId);
    season ??= known == null ? resultsSeason() : raceSeason(known);
    if (client == null && baseUrl == kNewsApiBaseUrl) {
      final body = await _loadSharedBody(season);
      if (body == null) return null;
      final parsed = parseRaceSessionResultsJson(body, raceId: raceId);
      if ((parsed == null || parsed.isEmpty) && awaitingRaceResult(known)) {
        // 막 끝난 그랑프리인데 저장분에 결과가 없다 — 6시간을 기다리지 않고 30분 수명으로
        // 다시 본다. 안 그러면 결과가 올라온 뒤에도 '준비 중'이 6시간 남는다(이 화면을 여는
        // 기기만, 결과가 들어올 때까지 30분에 1건).
        final fresh = await _loadSharedBody(
          season,
          maxAge: kRaceResultsAwaitingTtl,
        );
        if (fresh != null && !identical(fresh, body)) {
          return parseRaceSessionResultsJson(fresh, raceId: raceId);
        }
      }
      return parsed;
    }
    final httpClient = client ?? http.Client();
    try {
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/race-results',
        queryParameters: {'season': '$season', 'raceId': raceId},
      );
      final response = await httpClient
          .get(uri)
          .timeout(kRaceResultsFetchTimeout);
      if (response.statusCode != 200) return null;
      return parseRaceSessionResultsJson(
        utf8.decode(response.bodyBytes),
        raceId: raceId,
      );
    } catch (_) {
      return null; // 실패 → 화면은 정적 결과/준비 중 카드 유지.
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 서킷의 지난 기록. 서버가 모든 시즌 그랑프리의 기록을 응답마다 함께 싣기 때문에,
  /// 홈이 이미 받아 둔 기본 시즌 본문(6시간 캐시)에서 읽는다 — 다가오는 GP 상세를
  /// 연다고 새 시즌 본문을 따로 받지 않는다(Vercel 요청 절약).
  @override
  Future<CircuitHistory?> fetchCircuitHistory({required String raceId}) async {
    if (client != null || baseUrl != kNewsApiBaseUrl) return null;
    final body = await _loadSharedBody(resultsSeason());
    return body == null ? null : parseCircuitHistoryJson(body, raceId: raceId);
  }

  @override
  Future<LatestRaceResult?> fetchLatest({int? season}) async {
    season ??= resultsSeason();
    if (client == null && baseUrl == kNewsApiBaseUrl) {
      final body = await _loadSharedBody(season);
      return body == null ? null : parseLatestRaceResultJson(body);
    }
    final httpClient = client ?? http.Client();
    try {
      // raceId 필터 없이 시즌 전체를 받아 마지막(최신) 라운드를 고른다.
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/race-results',
        queryParameters: {'season': '$season'},
      );
      final response = await httpClient
          .get(uri)
          .timeout(kRaceResultsFetchTimeout);
      if (response.statusCode != 200) return null;
      return parseLatestRaceResultJson(utf8.decode(response.bodyBytes));
    } catch (_) {
      return null; // 홈 카드는 실패 시 그냥 표시하지 않는다.
    } finally {
      if (client == null) httpClient.close();
    }
  }

  @override
  Future<SeasonRaceResults?> fetchSeasonResults({int? season}) async {
    season ??= resultsSeason();
    if (client == null && baseUrl == kNewsApiBaseUrl) {
      final body = await _loadSharedBody(season);
      return body == null ? null : parseSeasonRaceResultsJson(body);
    }
    final httpClient = client ?? http.Client();
    try {
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/race-results',
        queryParameters: {'season': '$season'},
      );
      final response = await httpClient
          .get(uri)
          .timeout(kRaceResultsFetchTimeout);
      if (response.statusCode != 200) return null;
      return parseSeasonRaceResultsJson(utf8.decode(response.bodyBytes));
    } catch (_) {
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<String?> _loadSharedBody(
    int season, {
    Duration maxAge = kRaceResultsCacheTtl,
  }) async {
    final now = DateTime.now();
    final memoryBody = _memoryBody;
    final memoryAt = _memoryFetchedAt;
    if (memoryBody != null &&
        memoryAt != null &&
        _memorySeason == season &&
        now.difference(memoryAt) < maxAge) {
      return memoryBody;
    }

    final pending = _sharedLoads[season];
    if (pending != null) return pending;
    final load = _readOrFetchSharedBody(season, now, maxAge);
    _sharedLoads[season] = load;
    try {
      return await load;
    } finally {
      if (identical(_sharedLoads[season], load)) _sharedLoads.remove(season);
    }
  }

  Future<String?> _readOrFetchSharedBody(
    int season,
    DateTime now,
    Duration maxAge,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final bodyKey = '${_cacheBodyKey}_$season';
    final timeKey = '${_cacheTimeKey}_$season';
    final diskBody = preferences.getString(bodyKey);
    final diskTimeMillis = preferences.getInt(timeKey);
    final diskAt = diskTimeMillis == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(diskTimeMillis);
    if (diskBody != null && diskAt != null && now.difference(diskAt) < maxAge) {
      _memoryBody = diskBody;
      _memoryFetchedAt = diskAt;
      _memorySeason = season;
      return diskBody;
    }

    final httpClient = http.Client();
    try {
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/race-results',
        queryParameters: {'season': '$season'},
      );
      final response = await httpClient
          .get(uri)
          .timeout(kRaceResultsFetchTimeout);
      if (response.statusCode != 200) {
        reportHttpStatus('race_results', response.statusCode);
        return diskBody;
      }
      final body = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(body);
      // 10/31 사고 유형: 원격 fetch 실패를 Vercel 라우트가 f1dbTag "" + 빈 배열의
      // 200 으로 감췄다. 개막 전 빈 races 는 정상이라 태그로만 판별한다.
      if (decoded is! Map || (decoded['f1dbTag'] ?? '') == '') {
        reportDataAnomaly('race_results', 'missing f1dbTag in 200 response');
      }
      // 서버가 서빙 시즌을 올리면 지난 시즌 요청에 다른 시즌·빈 races 를 200 으로 준다.
      // 끝난 시즌 결과가 빈 값으로 바뀔 일은 없으므로, 받아 둔 본문이 있으면 그걸 지킨다
      // (덮어쓰면 시즌 리캡이 '불러올 수 없음'이 된다). 확인 시각만 갱신해 재요청을 막는다.
      if (diskBody != null &&
          decoded is Map &&
          _losesSeasonData(decoded, season, diskBody)) {
        _memoryBody = diskBody;
        _memoryFetchedAt = now;
        _memorySeason = season;
        await preferences.setInt(timeKey, now.millisecondsSinceEpoch);
        return diskBody;
      }
      _memoryBody = body;
      _memoryFetchedAt = now;
      _memorySeason = season;
      await Future.wait([
        preferences.setString(bodyKey, body),
        preferences.setInt(timeKey, now.millisecondsSinceEpoch),
      ]);
      return body;
    } catch (error, stackTrace) {
      reportSilentFailure('race_results', error, stackTrace);
      return diskBody;
    } finally {
      httpClient.close();
    }
  }
}

/// 새 응답으로 덮어쓰면 저장분의 결과를 잃는지 — 다른 시즌의 응답이거나, races 가
/// 비었는데 저장분에는 결과가 있을 때.
bool _losesSeasonData(
  Map<dynamic, dynamic> fresh,
  int season,
  String diskBody,
) {
  final freshSeason = fresh['season'];
  final freshRaces = fresh['races'];
  final mismatched = freshSeason is int && freshSeason != season;
  final empty = freshRaces is! List || freshRaces.isEmpty;
  if (!mismatched && !empty) return false;
  try {
    final disk = jsonDecode(diskBody);
    return disk is Map &&
        disk['races'] is List &&
        (disk['races'] as List).isNotEmpty;
  } catch (_) {
    return false;
  }
}

SeasonRaceResults? parseSeasonRaceResultsJson(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['races'] is! List) return null;

    final raceResults = <String, List<RaceResultEntry>>{};
    final championshipResults = <String, List<RaceResultEntry>>{};
    final qualifyingResults = <String, List<RaceResultEntry>>{};
    for (final rawRace in decoded['races'] as List) {
      if (rawRace is! Map || rawRace['raceId'] is! String) continue;
      final raceId = rawRace['raceId'] as String;
      if (rawRace['sessions'] is List) {
        for (final rawSession in rawRace['sessions'] as List) {
          if (rawSession is! Map || rawSession['sessionType'] != 'QUALIFYING') {
            continue;
          }
          final qualifying = _parseResultData(rawSession, raceId: raceId);
          if (qualifying != null) {
            qualifyingResults[raceId] = qualifying.entries;
          }
        }
      }
      final raceData = _raceDataFromSeasonRow(rawRace, raceId: raceId);
      if (raceData == null) continue;
      raceResults[raceId] = raceData.entries;

      final pointsByDriver = <String, num>{
        for (final entry in raceData.entries) entry.driverKo: entry.points,
      };
      if (rawRace['sessions'] is List) {
        for (final rawSession in rawRace['sessions'] as List) {
          if (rawSession is! Map || rawSession['sessionType'] != 'SPRINT') {
            continue;
          }
          final sprint = _parseResultData(rawSession, raceId: raceId);
          if (sprint == null) continue;
          for (final entry in sprint.entries) {
            pointsByDriver.update(
              entry.driverKo,
              (points) => points + entry.points,
              ifAbsent: () => entry.points,
            );
          }
        }
      }
      championshipResults[raceId] = [
        for (final entry in raceData.entries)
          entry.copyWith(
            points: pointsByDriver[entry.driverKo] ?? entry.points,
          ),
      ];
    }
    if (raceResults.isEmpty) return null;
    return SeasonRaceResults(
      raceResultsByRaceId: Map.unmodifiable(raceResults),
      championshipResultsByRaceId: Map.unmodifiable(championshipResults),
      qualifyingResultsByRaceId: Map.unmodifiable(qualifyingResults),
    );
  } catch (_) {
    return null;
  }
}

RaceResultData? _raceDataFromSeasonRow(Map rawRace, {required String raceId}) {
  final root = _parseResultData(rawRace, raceId: raceId);
  if (root != null) return root;
  if (rawRace['sessions'] is! List) return null;
  for (final rawSession in rawRace['sessions'] as List) {
    if (rawSession is Map && rawSession['sessionType'] == 'RACE') {
      return _parseResultData(rawSession, raceId: raceId);
    }
  }
  return null;
}

/// 응답에서 가장 최근(서버가 라운드 오름차순 정렬 → 마지막 항목) 유효 결과를
/// 찾아 파싱한다. 유효 결과가 하나도 없으면 null(홈 카드 미표시).
LatestRaceResult? parseLatestRaceResultJson(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['races'] is! List) return null;

    LatestRaceResult? latest;
    for (final rawRace in decoded['races'] as List) {
      if (rawRace is! Map || rawRace['raceId'] is! String) continue;
      final raceId = rawRace['raceId'] as String;
      if (rawRace['sessions'] is List) {
        for (final rawSession in rawRace['sessions'] as List) {
          if (rawSession is! Map || rawSession['sessionType'] is! String) {
            continue;
          }
          final data = _parseResultData(rawSession, raceId: raceId);
          if (data != null) {
            latest = LatestRaceResult(
              raceId: raceId,
              data: data,
              sessionType: rawSession['sessionType'] as String,
            );
          }
        }
      } else {
        final data = parseRaceResultJson(body, raceId: raceId);
        if (data != null) latest = LatestRaceResult(raceId: raceId, data: data);
      }
    }
    return latest;
  } catch (_) {
    return null;
  }
}

RaceResultData? _parseResultData(Map rawResult, {required String raceId}) {
  final entries = <RaceResultEntry>[];
  if (rawResult['results'] is List) {
    for (final rawRow in rawResult['results'] as List) {
      if (rawRow is! Map) continue;
      final row = RaceResultEntry.fromJson(rawRow.cast<String, dynamic>());
      if (row == null) continue;
      final fixedTeam = fixedDriverTeamAssignment(
        driverKo: row.driverKo,
        driverEn: row.driverEn,
        raceId: raceId,
      );
      entries.add(
        fixedTeam == null
            ? row
            : row.copyWith(teamKo: fixedTeam.teamKo, teamEn: fixedTeam.teamEn),
      );
    }
  }
  if (entries.length < 10) return null;
  entries.sort((a, b) => a.position.compareTo(b.position));
  return RaceResultData(
    status: rawResult['status'] == 'provisional' ? 'provisional' : 'official',
    entries: entries,
  );
}

/// 응답에서 [raceId] 의 세션별 결과 목록을 파싱한다(주말 진행 순서 유지).
/// sessions 배열이 없는 구버전 응답은 최상위 results(레이스)로 폴백.
/// 유효 세션이 하나도 없으면 null(호출부는 기존 카드 유지).
List<SessionResultData>? parseRaceSessionResultsJson(
  String body, {
  required String raceId,
}) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['races'] is! List) return null;

    for (final rawRace in decoded['races'] as List) {
      if (rawRace is! Map || rawRace['raceId'] != raceId) continue;

      final sessions = <SessionResultData>[];
      if (rawRace['sessions'] is List) {
        for (final rawSession in rawRace['sessions'] as List) {
          if (rawSession is! Map || rawSession['sessionType'] is! String) {
            continue;
          }
          final parsed = _parseResultData(rawSession, raceId: raceId);
          if (parsed == null) continue;
          // 패스티스트 랩·오늘의 드라이버는 그랑프리에 한 번 — 레이스 세션에 붙인다.
          final data = rawSession['sessionType'] == 'RACE'
              ? RaceResultData(
                  status: parsed.status,
                  entries: parsed.entries,
                  fastestLap: RaceHighlight.fromJson(rawRace['fastestLap']),
                  driverOfTheDay: RaceHighlight.fromJson(
                    rawRace['driverOfTheDay'],
                  ),
                )
              : parsed;
          sessions.add(
            SessionResultData(
              sessionType: rawSession['sessionType'] as String,
              data: data,
            ),
          );
        }
      }
      if (sessions.isEmpty) {
        final data = _parseResultData(rawRace, raceId: raceId);
        if (data != null) {
          sessions.add(SessionResultData(sessionType: 'RACE', data: data));
        }
      }
      return sessions.isEmpty ? null : sessions;
    }
    return null; // 해당 raceId 결과 없음(아직 미개최 등)
  } catch (_) {
    return null;
  }
}

/// 응답에서 [raceId] 의 결과를 찾아 파싱한다. 깨진 행은 건너뛰되,
/// 완주 분류로 보기 어려운 규모(10행 미만)면 불완전 응답으로 보고 null.
RaceResultData? parseRaceResultJson(String body, {required String raceId}) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['races'] is! List) return null;

    for (final rawRace in decoded['races'] as List) {
      if (rawRace is! Map || rawRace['raceId'] != raceId) continue;

      return _parseResultData(rawRace, raceId: raceId);
    }
    return null; // 해당 raceId 결과 없음(아직 미개최 등)
  } catch (_) {
    return null;
  }
}
