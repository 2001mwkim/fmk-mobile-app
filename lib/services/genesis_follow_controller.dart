import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/genesis_follow.dart';
import 'error_reporting.dart';

/// WEC 팔로우 여부 — 홈 제목에서 Via Endurance 에 한 번이라도 들어오면 켜진다
/// (`AppModeController.setMode`, 2026-12-27 에 설정 › 팔로우 스위치를 없앴다). 기본은 꺼짐 — F1 만 보는 대다수 사용자의 홈은
/// 그대로다. 키 이름은 제네시스만 보여주던 첫 버전의 것을 그대로 쓴다(켜 둔 사람 유지).
const String followGenesisPrefsKey = 'follow_genesis';

/// `/genesis.json` 을 받던 옛 저장분(`genesis_follow_cache_*`)과 키를 나눈다 — 옛 저장분엔
/// 엔트리·순위가 없어서, 같은 키면 업데이트 뒤 6시간 동안 빈 순위 탭이 보인다.
const String genesisFollowCachePrefsKey = 'wec_follow_cache_json';
const String genesisFollowCacheAtPrefsKey = 'wec_follow_cache_at_ms';

/// MY WEC TEAM — 고른 제조사 id(collector `manufacturers[].id`). 없으면 제네시스.
const String myWecTeamPrefsKey = 'my_wec_team';

/// Via Endurance 에 처음 들어왔을 때 MY WEC TEAM 을 한 번 물었는지.
const String wecTeamPromptedPrefsKey = 'wec_team_prompted_v1';

/// 번들 사본 — 서버 `/wec.json` 응답에서 소식만 뺀 것. 서버에 한 번도 닿지 못한
/// 기기에서도 일정·엔트리·지난 시즌 순위가 보이게 한다.
const String kGenesisFollowAsset = 'assets/genesis_follow.json';

const bool _kIsReleaseBuild = bool.fromEnvironment('dart.vm.product');

/// collector 가 Cloudflare 뒤에서 서빙한다(Vercel 미사용 — 무료 한도와 무관).
const String kGenesisFollowUrl = String.fromEnvironment(
  'GENESIS_FOLLOW_URL',
  defaultValue: _kIsReleaseBuild
      ? 'https://live.formulamagazine.kr/wec.json'
      : 'http://localhost:8787/wec.json',
);

/// 일정은 사람이 가끔 고치고, 결과·순위는 레이스 뒤 서버가 6시간마다 확인하며,
/// 보도자료는 한 달에 몇 건이라 6시간이면 충분하다.
/// **팔로우를 켠 기기만** 요청한다 — 디바이스당 하루 최대 4건(끈 기기는 0건).
const Duration kGenesisFollowCacheTtl = Duration(hours: 6);

class GenesisFollowController extends ChangeNotifier {
  GenesisFollowController({
    http.Client? client,
    DateTime Function()? clock,
    Future<String> Function()? loadBundled,
  })
    // ignore: prefer_initializing_formals
    : _client = client,
       _clock = clock ?? DateTime.now,
       _loadBundled =
           loadBundled ?? (() => rootBundle.loadString(kGenesisFollowAsset));

  final http.Client? _client;
  final DateTime Function() _clock;
  final Future<String> Function() _loadBundled;

  bool _following = false;
  bool _loaded = false;
  String? _storedTeamId;
  GenesisFollowData? _data;
  DateTime? _fetchedAt;
  bool _lastFetchFailed = false;
  Future<void>? _inFlight;

  bool get following => _following;
  bool get isLoaded => _loaded;
  GenesisFollowData? get data => _following ? _data : null;

  /// MY WEC TEAM 의 제조사 id. 고른 적이 없거나 고른 제조사가 이번 시즌 목록에서
  /// 빠졌으면 기본 팀(제네시스)으로 돌아간다. 순위·엔트리·결과에서 이 팀 줄을 표시한다.
  String? get myTeamId {
    final data = this.data;
    if (data == null) return null;
    final stored = _storedTeamId;
    // manufacturers 에는 지난 시즌 순위용으로 떠난 제조사도 남으므로, 이번 시즌
    // 엔트리에 차가 있는 목록(선택 시트와 같은 목록)으로 확인한다.
    if (stored != null &&
        data.selectableManufacturers.any((m) => m.id == stored)) {
      return stored;
    }
    return data.followedManufacturerId;
  }

  /// MY WEC TEAM 을 한 번 물어볼 차례인지 — 고른 적이 없고 물은 적도 없을 때만 true.
  /// 말없이 제네시스로 정해지던 것을 첫 진입 때 한 번 고르게 하려는 것(2026-12-27).
  /// 건너뛰면 기본 팀 그대로다. '물었음' 기록은 [markTeamPrompted].
  Future<bool> shouldPromptTeam() async {
    if (_storedTeamId != null) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(wecTeamPromptedPrefsKey) ?? false) return false;
      return prefs.getString(myWecTeamPrefsKey) == null;
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_prefs', error, stack);
      return false;
    }
  }

  /// 선택 시트를 실제로 띄운 뒤에 부른다 — 띄우기 전에 적으면 시트가 못 뜬 경우
  /// (다른 화면이 앞에 있음)에도 다시 묻지 않게 된다.
  Future<void> markTeamPrompted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(wecTeamPromptedPrefsKey, true);
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_prefs', error, stack);
    }
  }

  /// [myTeamId] 가 서버가 두 대의 성적을 따로 주는 기본 팀(제네시스)인지.
  bool get isDefaultTeam => myTeamId == data?.followedManufacturerId;

  Future<void> setMyTeam(String manufacturerId) async {
    _storedTeamId = manufacturerId;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(myWecTeamPrefsKey, manufacturerId);
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_prefs', error, stack);
    }
  }

  /// 마지막 서버 확인이 실패해 저장분·번들 사본을 보여주는 중인지.
  bool get lastFetchFailed => _lastFetchFailed;

  /// 저장된 팔로우 여부를 읽고, 켜져 있으면 데이터도 준비한다.
  Future<void> load() async {
    if (!_loaded) {
      try {
        final prefs = await SharedPreferences.getInstance();
        _following = prefs.getBool(followGenesisPrefsKey) ?? false;
        _storedTeamId = prefs.getString(myWecTeamPrefsKey);
      } catch (error, stack) {
        reportSilentFailure('genesis_follow_prefs', error, stack);
      }
      _loaded = true;
      notifyListeners();
    }
    if (_following) await refresh();
  }

  Future<void> setFollowing(bool value) async {
    _following = value;
    _loaded = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(followGenesisPrefsKey, value);
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_prefs', error, stack);
    }
    if (value) await refresh();
  }

  /// 데이터 준비. 6시간 안에 받은 게 있으면 그대로 쓰고, [force] 면 서버를 다시 본다
  /// (당겨서 새로고침 — 사용자가 직접 한 요청만).
  Future<void> refresh({bool force = false}) {
    if (!_following) return Future.value();
    final at = _fetchedAt;
    if (!force &&
        _data != null &&
        at != null &&
        _clock().difference(at) < kGenesisFollowCacheTtl) {
      return Future.value();
    }
    return _inFlight ??= _refresh(force).whenComplete(() => _inFlight = null);
  }

  Future<void> _refresh(bool force) async {
    SharedPreferences? prefs;
    String? cachedRaw;
    DateTime? cachedAt;
    try {
      prefs = await SharedPreferences.getInstance();
      cachedRaw = prefs.getString(genesisFollowCachePrefsKey);
      final ms = prefs.getInt(genesisFollowCacheAtPrefsKey);
      if (ms != null) cachedAt = DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_cache_read', error, stack);
    }
    final cached = _decode(cachedRaw);
    final now = _clock();
    if (!force &&
        cached != null &&
        cachedAt != null &&
        !now.difference(cachedAt).isNegative &&
        now.difference(cachedAt) < kGenesisFollowCacheTtl) {
      _set(cached, at: cachedAt, failed: false);
      return;
    }

    try {
      final uri = Uri.parse(kGenesisFollowUrl);
      final response =
          await (_client != null ? _client.get(uri) : http.get(uri)).timeout(
            const Duration(seconds: 8),
          );
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', uri);
      }
      final body = utf8.decode(response.bodyBytes);
      final parsed = _decode(body);
      if (parsed == null) throw const FormatException('Invalid wec.json');
      try {
        await prefs?.setString(genesisFollowCachePrefsKey, body);
        await prefs?.setInt(
          genesisFollowCacheAtPrefsKey,
          now.millisecondsSinceEpoch,
        );
      } catch (error, stack) {
        reportSilentFailure('genesis_follow_cache_write', error, stack);
      }
      _set(parsed, at: now, failed: false);
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_fetch', error, stack);
      // 저장분 → 번들 사본 순으로 버틴다. 실패는 짧게만 기억해 다음 화면에서
      // 다시 시도한다(타이어 파일과 같은 방식).
      final fallback = cached ?? _data ?? await _bundled();
      _set(
        fallback,
        at: now.subtract(kGenesisFollowCacheTtl - const Duration(minutes: 5)),
        failed: true,
      );
    }
  }

  Future<GenesisFollowData?> _bundled() async {
    try {
      return _decode(await _loadBundled());
    } catch (error, stack) {
      reportSilentFailure('genesis_follow_bundle', error, stack);
      return null;
    }
  }

  GenesisFollowData? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return GenesisFollowData.tryParse(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  void _set(
    GenesisFollowData? data, {
    required DateTime at,
    required bool failed,
  }) {
    _data = data;
    _fetchedAt = at;
    _lastFetchFailed = failed;
    notifyListeners();
  }
}

final GenesisFollowController genesisFollowController =
    GenesisFollowController();
