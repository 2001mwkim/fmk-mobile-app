import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/genesis_follow.dart';
import 'error_reporting.dart';

/// 제네시스 마그마 레이싱 팔로우 여부(설정 › 팔로우). 기본은 꺼짐 — F1 만 보는
/// 대다수 사용자의 홈·소식 화면은 그대로다.
const String followGenesisPrefsKey = 'follow_genesis';
const String genesisFollowCachePrefsKey = 'genesis_follow_cache_json';
const String genesisFollowCacheAtPrefsKey = 'genesis_follow_cache_at_ms';

/// 번들 사본(collector `data/wec.json` 과 같은 파일). 서버에 한 번도 닿지 못한
/// 기기에서도 일정이 보이게 한다 — 소식은 서버 응답에만 있다.
const String kGenesisFollowAsset = 'assets/genesis_follow.json';

const bool _kIsReleaseBuild = bool.fromEnvironment('dart.vm.product');

/// collector 가 Cloudflare 뒤에서 서빙한다(Vercel 미사용 — 무료 한도와 무관).
const String kGenesisFollowUrl = String.fromEnvironment(
  'GENESIS_FOLLOW_URL',
  defaultValue: _kIsReleaseBuild
      ? 'https://live.formulamagazine.kr/genesis.json'
      : 'http://localhost:8787/genesis.json',
);

/// 일정은 사람이 가끔 고치고 보도자료는 한 달에 몇 건이라 6시간이면 충분하다.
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
  GenesisFollowData? _data;
  DateTime? _fetchedAt;
  bool _lastFetchFailed = false;
  Future<void>? _inFlight;

  bool get following => _following;
  bool get isLoaded => _loaded;
  GenesisFollowData? get data => _following ? _data : null;

  /// 마지막 서버 확인이 실패해 저장분·번들 사본을 보여주는 중인지.
  bool get lastFetchFailed => _lastFetchFailed;

  /// 저장된 팔로우 여부를 읽고, 켜져 있으면 데이터도 준비한다.
  Future<void> load() async {
    if (!_loaded) {
      try {
        final prefs = await SharedPreferences.getInstance();
        _following = prefs.getBool(followGenesisPrefsKey) ?? false;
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
      if (parsed == null) throw const FormatException('Invalid genesis.json');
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
