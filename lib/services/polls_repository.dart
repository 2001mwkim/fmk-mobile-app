import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/prediction_leaderboard.dart';
import '../models/race_poll.dart';
import 'error_reporting.dart';
import 'live_session_service.dart';

/// 팬 투표(우승·폴 예측, 레이스 평점) — collector `/polls.json`, `/polls/vote`.
///
/// live.json 과 같은 Cloudflare 호스트를 쓴다(Vercel 0건). 조회는 GP 상세를
/// 열 때만, 메모리 60초 캐시 → 디바이스당 하루 수 건 수준. 계정이 없으므로
/// 설치마다 무작위 UUID v4 를 만들어 보내고, 서버는 소금 친 해시만 저장한다.
String? pollsBaseUrlFor(String liveJsonUrl) {
  const suffix = '/live.json';
  if (!liveJsonUrl.endsWith(suffix)) return null;
  return liveJsonUrl.substring(0, liveJsonUrl.length - suffix.length);
}

const String _deviceIdKey = 'polls_device_id';
String _myVoteKey(String raceId, PollKind kind) =>
    'poll_vote_${raceId}_${kind.wire}';

/// 기록 이전 결과 — [nickname] 이 있으면 성공.
enum TransferError { notFound, rateLimited, failed }

class TransferResult {
  const TransferResult.ok(String this.nickname) : error = null;
  const TransferResult.failed(TransferError this.error) : nickname = null;

  final String? nickname;
  final TransferError? error;
}

/// 투표 실패 사유 — 화면 안내 문구를 고르는 데 쓴다.
enum VoteError { closed, rateLimited, failed }

class VoteResult {
  const VoteResult.ok(RacePoll this.poll) : error = null;
  const VoteResult.failed(VoteError this.error) : poll = null;

  final RacePoll? poll;
  final VoteError? error;
}

class PollsRepository {
  PollsRepository({String? baseUrl, this.client})
    : baseUrl = baseUrl ?? pollsBaseUrlFor(kLiveJsonUrl);

  /// null 이면(지원 안 하는 live URL) 투표 카드를 띄우지 않는다.
  final String? baseUrl;
  final http.Client? client;

  static const Duration _cacheTtl = Duration(seconds: 60);
  static final Map<String, (DateTime, RacePoll)> _cache = {};

  /// 예측 랭킹은 F1DB 릴리스 때만 바뀐다 — 화면을 열 때만 부르고 5분 캐시해
  /// 디바이스당 하루 수 건으로 묶는다(순위표는 엣지 캐시, 내 순위는 Railway 직행).
  static const Duration _rankingCacheTtl = Duration(minutes: 5);
  /// 키는 "시즌|GP"(기본 시즌·시즌 순위표는 빈 칸).
  static final Map<String, (DateTime, PredictionLeaderboard)> _leaderboardCache =
      {};
  static final Map<int?, (DateTime, MyPrediction)> _meCache = {};

  bool get isEnabled => baseUrl != null && baseUrl!.isNotEmpty;

  /// 이 기기에 저장된 '내 예측'이 바뀔 때마다 올라간다(투표·기록 이전·서버 기록 반영).
  ///
  /// 듣는 쪽이 둘이라 콜백 하나가 아니라 notifier 다: `main.dart` 는 방금 낸 예측의
  /// 마감 알림을 지우고, 홈 예측 카드는 GP 상세에서 낸 표를 바로 반영한다
  /// (홈은 IndexedStack 에 살아 있어 돌아와도 다시 만들어지지 않는다).
  static final ValueNotifier<int> myVotesRevision = ValueNotifier<int>(0);

  /// 캐시는 화면마다 새로 만드는 저장소끼리 공유하려고 static 이다 — 테스트 격리용.
  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _leaderboardCache.clear();
    _meCache.clear();
  }

  static bool _fresh(DateTime at) =>
      DateTime.now().difference(at) < _rankingCacheTtl;

  /// 시즌 예측 순위표(상위 100명). 미지원·실패는 null.
  ///
  /// [season] 을 비우면 서버가 고른 현재 시즌, [raceId] 를 주면 그 GP 한 번만
  /// 놓고 매긴 순위표. 조합마다 따로 5분 캐시하고 전부 엣지 캐시 대상이다.
  Future<PredictionLeaderboard?> fetchLeaderboard({
    bool force = false,
    int? season,
    String? raceId,
  }) async {
    if (!isEnabled) return null;
    final cacheKey = '${season ?? ''}|${raceId ?? ''}';
    final cached = _leaderboardCache[cacheKey];
    if (!force && cached != null && _fresh(cached.$1)) return cached.$2;
    final httpClient = client ?? http.Client();
    try {
      final query = {
        if (season != null) 'season': '$season',
        'raceId': ?raceId,
      };
      final response = await httpClient
          .get(
            Uri.parse(
              '$baseUrl/polls/leaderboard.json',
            ).replace(queryParameters: query.isEmpty ? null : query),
          )
          .timeout(kLiveFetchTimeout);
      if (response.statusCode != 200) {
        reportHttpStatus('polls_leaderboard', response.statusCode);
        return null;
      }
      final board = PredictionLeaderboard.tryParse(
        utf8.decode(response.bodyBytes),
      );
      if (board != null) _leaderboardCache[cacheKey] = (DateTime.now(), board);
      return board;
    } catch (error, stackTrace) {
      reportSilentFailure('polls_leaderboard', error, stackTrace);
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 이 기기의 순위·GP별 기록·인증 코드. 미지원·실패는 null.
  ///
  /// deviceId 가 URL·로그에 남지 않게 POST 본문으로 보낸다. [onlyIfParticipant]
  /// 면 아직 한 번도 투표하지 않은 기기(deviceId 없음)는 요청 없이 null —
  /// GP 상세를 여는 것만으로 식별자를 만들거나 서버를 부르지 않기 위함.
  Future<MyPrediction?> fetchMe({
    bool force = false,
    bool onlyIfParticipant = false,
    int? season,
  }) async {
    if (!isEnabled) return null;
    final cached = _meCache[season];
    if (!force && cached != null && _fresh(cached.$1)) return cached.$2;
    if (onlyIfParticipant && !await hasDeviceId()) return null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            Uri.parse('$baseUrl/polls/me'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'deviceId': await deviceId(),
              'season': ?season,
            }),
          )
          .timeout(kLiveFetchTimeout);
      if (response.statusCode != 200) {
        reportHttpStatus('polls_me', response.statusCode);
        return null;
      }
      final me = MyPrediction.tryParse(utf8.decode(response.bodyBytes));
      if (me != null) _meCache[season] = (DateTime.now(), me);
      return me;
    } catch (error, stackTrace) {
      reportSilentFailure('polls_me', error, stackTrace);
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 집계 조회. 미지원·미존재(404)·실패는 null.
  Future<RacePoll?> fetch(String raceId, {bool force = false}) async {
    if (!isEnabled) return null;
    final cached = _cache[raceId];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _cacheTtl) {
      return cached.$2;
    }
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(
            Uri.parse(
              '$baseUrl/polls.json',
            ).replace(queryParameters: {'raceId': raceId}),
          )
          .timeout(kLiveFetchTimeout);
      if (response.statusCode != 200) {
        reportHttpStatus('polls', response.statusCode);
        return null;
      }
      final poll = RacePoll.tryParse(utf8.decode(response.bodyBytes));
      if (poll != null) _cache[raceId] = (DateTime.now(), poll);
      return poll;
    } catch (error, stackTrace) {
      reportSilentFailure('polls', error, stackTrace);
      return null;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 투표(같은 종류를 다시 보내면 서버가 이전 표를 바꾼다).
  Future<VoteResult> vote({
    required String raceId,
    required PollKind kind,
    required Object value,
  }) async {
    if (!isEnabled) return const VoteResult.failed(VoteError.failed);
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            Uri.parse('$baseUrl/polls/vote'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'raceId': raceId,
              'kind': kind.wire,
              'value': value,
              'deviceId': await deviceId(),
            }),
          )
          .timeout(kLiveFetchTimeout);
      switch (response.statusCode) {
        case 200:
          final poll = RacePoll.tryParse(utf8.decode(response.bodyBytes));
          if (poll == null) return const VoteResult.failed(VoteError.failed);
          _cache[raceId] = (DateTime.now(), poll);
          // 새 예측이 '내 기록'에 바로 보이도록 내 순위 캐시를 버린다.
          if (kind != PollKind.rating) _meCache.clear();
          await _saveMyVote(raceId, kind, '$value');
          return VoteResult.ok(poll);
        case 409:
          return const VoteResult.failed(VoteError.closed);
        case 429:
          return const VoteResult.failed(VoteError.rateLimited);
        default:
          reportHttpStatus('polls_vote', response.statusCode);
          return const VoteResult.failed(VoteError.failed);
      }
    } catch (error, stackTrace) {
      reportSilentFailure('polls_vote', error, stackTrace);
      return const VoteResult.failed(VoteError.failed);
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 다른 기기의 기록 이전 코드를 넣어 그 기록(닉네임·점수·예측)을 이어 쓴다.
  ///
  /// 서버가 "이 기기 → 원래 기록" 연결만 저장하므로 이 기기의 식별자는 그대로다.
  /// 이 기기에서 그 전에 낸 표는 합쳐지지 않는다(여러 기기로 찍어 두고 맞은 것만
  /// 골라 붙이는 조작을 막으려는 서버 규칙).
  Future<TransferResult> transfer(String code) async {
    if (!isEnabled) return const TransferResult.failed(TransferError.failed);
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            Uri.parse('$baseUrl/polls/transfer'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'deviceId': await deviceId(), 'code': code}),
          )
          .timeout(kLiveFetchTimeout);
      switch (response.statusCode) {
        case 200:
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          final nickname = decoded is Map ? decoded['nickname'] : null;
          if (nickname is! String) {
            return const TransferResult.failed(TransferError.failed);
          }
          _meCache.clear();
          // 이 기기에서 그 전에 낸 표는 서버에서 버려진다 — 기기에 남은 '내 예측'도
          // 지워야 카드가 없는 표를 보여 주지 않는다. 이어받은 기록의 표는
          // 화면이 `rememberServerPicks` 로 다시 채운다.
          await _clearMyVotes();
          return TransferResult.ok(nickname);
        case 400 || 404:
          return const TransferResult.failed(TransferError.notFound);
        case 429:
          return const TransferResult.failed(TransferError.rateLimited);
        default:
          reportHttpStatus('polls_transfer', response.statusCode);
          return const TransferResult.failed(TransferError.failed);
      }
    } catch (error, stackTrace) {
      reportSilentFailure('polls_transfer', error, stackTrace);
      return const TransferResult.failed(TransferError.failed);
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 이 기기에서 낸 표(화면에 '내 예측' 으로 보여준다). 없으면 null.
  Future<String?> myVote(String raceId, PollKind kind) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_myVoteKey(raceId, kind));
  }

  Future<void> _saveMyVote(String raceId, PollKind kind, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_myVoteKey(raceId, kind), value);
    if (kind != PollKind.rating) myVotesRevision.value++;
  }

  /// 서버 기록에 있는 이 GP 의 예측을 기기에 적어 둔다(투표는 보내지 않는다).
  ///
  /// 기록을 이전받은 기기는 저장된 표가 없어, 그대로 두면 홈 카드가 '예측하기'를
  /// 계속 띄우고 마감 알림도 온다. 기기에 이미 있는 값은 덮지 않는다 — 방금 낸
  /// 표가 5분 캐시된 예전 서버 기록에 밀리면 안 된다.
  Future<void> rememberServerPicks(
    String raceId,
    Map<PollKind, String> picks,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    var changed = false;
    for (final MapEntry(key: kind, value: pick) in picks.entries) {
      final key = _myVoteKey(raceId, kind);
      if (prefs.getString(key) != null) continue;
      await prefs.setString(key, pick);
      changed = true;
    }
    if (changed) myVotesRevision.value++;
  }

  Future<void> _clearMyVotes() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = [
      for (final key in prefs.getKeys())
        if (key.startsWith('poll_vote_')) key,
    ];
    for (final key in keys) {
      await prefs.remove(key);
    }
    if (keys.isNotEmpty) myVotesRevision.value++;
  }

  /// 이 기기가 식별자를 가진 적이 있는지(= 투표해 봤는지).
  static Future<bool> hasDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    return existing != null && isUuidV4(existing);
  }

  /// 설치별 익명 식별자(UUID v4). 처음 투표할 때 만든다.
  static Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && isUuidV4(existing)) return existing;
    final created = generateUuidV4();
    await prefs.setString(_deviceIdKey, created);
    return created;
  }
}

/// 의존성 없이 만드는 UUID v4(RFC 4122). 보안 난수를 쓴다.
String generateUuidV4([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

bool isUuidV4(String value) => RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
).hasMatch(value);
