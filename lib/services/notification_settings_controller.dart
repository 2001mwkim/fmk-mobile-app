import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/races.dart' as race_data;
import '../models/genesis_follow.dart' show WecRound;
import '../models/race.dart';
import 'genesis_follow_controller.dart';
import 'notification_service.dart';

// 신형: 카테고리별 on/off 키(notification_cat_<name>).
String _categoryKey(SessionCategory category) =>
    'notification_cat_${category.name}';

// 레거시: 전체/레이스만 2개 불리언(구버전에서 저장된 값 마이그레이션용).
const String _legacyAllSessionsKey = 'notification_all_sessions_30m';
const String _legacyRaceOnlyKey = 'notification_race_only_30m';

// 2026-11 세분화: 알림 시점·결과 알림·GP별 끄기.
const String _leadMinutesKey = 'notification_lead_minutes';
const String _resultRemindersKey = 'notification_result_reminders';
const String _mutedRacesKey = 'notification_muted_races';
// 2026-12: 예측 마감 알림.
const String _predictionRemindersKey = 'notification_prediction_reminders';
// 2026-12: WEC 레이스 시작 알림(WEC 팔로우를 켠 사람만 설정에 보인다).
const String _wecRaceRemindersKey = 'notification_wec_race_reminders';

/// 알림을 걸 WEC 라운드. 팔로우를 껐으면 빈 목록이라 걸려 있던 알림도 빠진다.
/// 앱을 막 켠 직후엔 WEC 데이터가 아직 없을 수 있어 준비를 기다린다(6시간 캐시).
Future<List<WecRound>> loadFollowedWecRounds() async {
  await genesisFollowController.load();
  return genesisFollowController.data?.rounds ?? const <WecRound>[];
}

/// 이 기기에서 이미 낸 예측(`<raceId>:<kind>`). 투표 저장 키
/// (`poll_vote_<raceId>_<kind>` — `polls_repository.dart`)에서 읽는다.
Future<Set<String>> loadVotedPredictions() async {
  final prefs = await SharedPreferences.getInstance();
  const prefix = 'poll_vote_';
  final voted = <String>{};
  for (final key in prefs.getKeys()) {
    if (!key.startsWith(prefix)) continue;
    final split = key.lastIndexOf('_');
    if (split <= prefix.length) continue;
    voted.add(
      predictionVoteKey(
        key.substring(prefix.length, split),
        key.substring(split + 1),
      ),
    );
  }
  return voted;
}

abstract class NotificationSettingsStore {
  Future<NotificationPreferences> load();
  Future<void> save(NotificationPreferences preferences);
}

class SharedPreferencesNotificationSettingsStore
    implements NotificationSettingsStore {
  const SharedPreferencesNotificationSettingsStore();

  @override
  Future<NotificationPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final storedLead = prefs.getInt(_leadMinutesKey);
    final options = NotificationPreferences(
      leadMinutes: notificationLeadMinuteOptions.contains(storedLead)
          ? storedLead!
          : defaultNotificationLeadMinutes,
      resultReminders: prefs.getBool(_resultRemindersKey) ?? false,
      predictionReminders: prefs.getBool(_predictionRemindersKey) ?? false,
      wecRaceReminders: prefs.getBool(_wecRaceRemindersKey) ?? false,
      mutedRaceIds: (prefs.getStringList(_mutedRacesKey) ?? const []).toSet(),
    );

    // 신형 키가 하나라도 있으면 신형으로 로드.
    final hasNew = SessionCategory.values.any(
      (category) => prefs.containsKey(_categoryKey(category)),
    );
    if (hasNew) {
      final categories = <SessionCategory>{
        for (final category in SessionCategory.values)
          if (prefs.getBool(_categoryKey(category)) ?? false) category,
      };
      return options.copyWith(categories: categories);
    }

    // 레거시(전체/레이스만) → 카테고리로 1회 마이그레이션.
    final legacyAll = prefs.getBool(_legacyAllSessionsKey) ?? false;
    final legacyRaceOnly = prefs.getBool(_legacyRaceOnlyKey) ?? false;
    if (legacyAll) {
      return options.copyWith(categories: SessionCategory.values.toSet());
    }
    if (legacyRaceOnly) {
      return options.copyWith(categories: {SessionCategory.race});
    }
    return options;
  }

  @override
  Future<void> save(NotificationPreferences preferences) async {
    final prefs = await SharedPreferences.getInstance();
    for (final category in SessionCategory.values) {
      await prefs.setBool(
        _categoryKey(category),
        preferences.contains(category),
      );
    }
    await prefs.setInt(_leadMinutesKey, preferences.leadMinutes);
    await prefs.setBool(_resultRemindersKey, preferences.resultReminders);
    await prefs.setBool(
      _predictionRemindersKey,
      preferences.predictionReminders,
    );
    await prefs.setBool(_wecRaceRemindersKey, preferences.wecRaceReminders);
    await prefs.setStringList(
      _mutedRacesKey,
      preferences.mutedRaceIds.toList()..sort(),
    );
    // 혼선 방지를 위해 레거시 키는 제거한다.
    await prefs.remove(_legacyAllSessionsKey);
    await prefs.remove(_legacyRaceOnlyKey);
  }
}

class NotificationSettingsUpdateResult {
  const NotificationSettingsUpdateResult({
    required this.preferences,
    required this.scheduledCount,
    this.permissionDenied = false,
  });

  final NotificationPreferences preferences;
  final int scheduledCount;
  final bool permissionDenied;
}

class NotificationSettingsController {
  NotificationSettingsController({
    NotificationSettingsStore? store,
    SessionNotificationScheduler? scheduler,
    SessionNotificationPlanner? planner,
    Iterable<Race>? races,
    DateTime Function()? now,
    Future<Set<String>> Function()? votedPredictions,
    Future<List<WecRound>> Function()? wecRounds,
  }) : _votedPredictions = votedPredictions ?? loadVotedPredictions,
       _wecRounds = wecRounds ?? loadFollowedWecRounds,
       _store = store ?? const SharedPreferencesNotificationSettingsStore(),
       _scheduler = scheduler ?? FlutterSessionNotificationScheduler(),
       _planner = planner ?? SessionNotificationPlanner(),
       _races = races ?? race_data.races,
       _now = now ?? DateTime.now;

  final NotificationSettingsStore _store;
  final SessionNotificationScheduler _scheduler;
  final SessionNotificationPlanner _planner;
  final Iterable<Race> _races;
  final DateTime Function() _now;
  final Future<Set<String>> Function() _votedPredictions;
  final Future<List<WecRound>> Function() _wecRounds;

  Future<NotificationPreferences> load() => _store.load();

  Future<NotificationSettingsUpdateResult> update({
    required SessionCategory category,
    required bool enabled,
  }) async {
    final current = await _store.load();
    return apply(current.withCategory(category, enabled));
  }

  /// 설정 전체를 한 번에 적용한다(온보딩·시점/결과 알림/GP 끄기 변경).
  /// 새로 켜지는 카테고리가 있을 때만 권한을 요청한다 — 시점만 바꿀 때마다
  /// 권한 팝업이 뜨면 안 된다.
  Future<NotificationSettingsUpdateResult> apply(
    NotificationPreferences next,
  ) async {
    final current = await _store.load();
    final enabling =
        next.categories.difference(current.categories).isNotEmpty ||
        (next.predictionReminders && !current.predictionReminders) ||
        (next.wecRaceReminders && !current.wecRaceReminders);

    // 켤 때만 권한을 확인한다(끄기만 할 땐 불필요). 거부되면 전부 끈다.
    if (enabling) {
      final granted = await _scheduler.requestPermission();
      if (!granted) {
        // 카테고리만 끄고 시점·결과 알림·GP 끄기 선택은 남긴다.
        final disabled = next.copyWith(
          categories: const {},
          predictionReminders: false,
          wecRaceReminders: false,
        );
        await _store.save(disabled);
        await _cancelAll();
        return NotificationSettingsUpdateResult(
          preferences: disabled,
          scheduledCount: 0,
          permissionDenied: true,
        );
      }
    }

    await _store.save(next);
    final int scheduledCount;
    try {
      scheduledCount = await _reschedule(next);
    } on NotificationPermissionDenied {
      return NotificationSettingsUpdateResult(
        preferences: next,
        scheduledCount: 0,
        permissionDenied: true,
      );
    }
    return NotificationSettingsUpdateResult(
      preferences: next,
      scheduledCount: scheduledCount,
    );
  }

  /// 앞선 다시 예약이 끝난 뒤에 돈다. 겹쳐 돌면 먼저 시작한 쪽이 예전 상태로 만든
  /// 알림을 나중에 걸어, 이미 낸 예측의 마감 알림이 살아남는다.
  Future<void> _refreshQueue = Future<void>.value();

  Future<int> refreshScheduledNotifications() {
    final run = _refreshQueue.then((_) => _refreshNow());
    _refreshQueue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<int> _refreshNow() async {
    final preferences = await _store.load();
    try {
      return await _reschedule(preferences);
    } on NotificationPermissionDenied {
      // Keep preferences so a later refresh can retry after authorization.
      return 0;
    }
  }

  Timer? _voteDebounce;

  /// 이 기기의 예측이 바뀌었다 — 방금 낸 예측의 마감 알림을 뺀다.
  ///
  /// 홈 카드는 폴·우승·포디움을 몇 초 간격으로 잇달아 보내고, 다시 예약은 알림
  /// 수백 개를 지웠다 거는 일이라 2초 모아서 한 번만 돈다. 예측 마감 알림을 꺼 둔
  /// 사람은 달라질 알림이 없으니 아무것도 하지 않는다.
  void onPredictionVotesChanged() {
    _voteDebounce?.cancel();
    _voteDebounce = Timer(const Duration(seconds: 2), () async {
      final preferences = await _store.load();
      if (!preferences.predictionReminders) return;
      await refreshScheduledNotifications();
    });
  }

  /// 마지막으로 예약에 쓴 WEC 일정(라운드 id 와 시작 시각). 같으면 다시 걸지 않는다.
  String? _wecSignature;
  Timer? _wecDebounce;

  static String _signatureOf(List<WecRound> rounds) => [
    for (final r in rounds)
      if (r.raceStart != null) '${r.id}@${r.raceStart!.toIso8601String()}',
  ].join(',');

  /// WEC 데이터가 바뀌었다(팔로우 켜고 끄기, 서버에서 시작 시각이 새로 내려옴).
  /// 컨트롤러가 화면을 그릴 때마다 알리므로, WEC 알림을 켠 사람만 그리고 일정이
  /// 실제로 달라졌을 때만 다시 예약한다.
  void onWecDataChanged() {
    _wecDebounce?.cancel();
    _wecDebounce = Timer(const Duration(seconds: 2), () async {
      final preferences = await _store.load();
      if (!preferences.wecRaceReminders) return;
      if (_signatureOf(await _wecRounds()) == _wecSignature) return;
      await refreshScheduledNotifications();
    });
  }

  Future<int> _reschedule(NotificationPreferences preferences) async {
    // WEC 라운드는 **취소 전에** 받아 둔다 — 캐시가 낡은 콜드 스타트에선 이게 실제
    // 네트워크 요청(최대 8초)이라, 취소한 뒤에 기다리면 그 사이 앱이 죽었을 때 F1
    // 알림까지 전부 사라진 채 남는다.
    final wecRounds = preferences.wecRaceReminders
        ? await _wecRounds()
        : const <WecRound>[];
    await _cancelAll();
    if (!preferences.schedulesAnything) return 0;

    final notifications = _planner.buildSchedule(
      races: _races,
      preferences: preferences,
      now: _now(),
      votedPredictions: preferences.predictionReminders
          ? await _votedPredictions()
          : const <String>{},
    );
    if (preferences.wecRaceReminders) {
      final rounds = wecRounds;
      _wecSignature = _signatureOf(rounds);
      notifications.addAll(
        _planner.buildWecSchedule(
          rounds: rounds,
          preferences: preferences,
          now: _now(),
        ),
      );
    }
    await _scheduler.schedule(notifications);
    return notifications.length;
  }

  Future<void> _cancelAll() {
    return _scheduler.cancelNotifications(_planner.allNotificationIds(_races));
  }
}

final notificationSettingsController = NotificationSettingsController();
