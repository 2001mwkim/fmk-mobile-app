import 'package:shared_preferences/shared_preferences.dart';

import '../models/season_recap.dart';

/// 리캡용 "챙겨본 레이스" 선택을 폰에 저장한다(2026-12).
///
/// 서버로 보내지 않는다 — 리캡을 다시 열어도 같은 결과가 나오게 하려는 것뿐이다.
/// 시즌마다 키를 따로 써서 내년 리캡과 섞이지 않게 한다.
class RecapWatchStore {
  const RecapWatchStore({this.season = 2026});

  final int season;

  String get _done => 'recap_${season}_setup_done';
  String get _watched => 'recap_${season}_watched';
  String get _quali => 'recap_${season}_include_qualifying';
  String get _practice => 'recap_${season}_include_practice';
  String get _favorite => 'recap_${season}_favorite';
  String get _attended => 'recap_${season}_attended';
  String get _known => 'recap_${season}_known_races';

  /// 설문할 때 이미 끝나 있던 레이스. 그 뒤에 새 레이스(최종전)가 끝나면 리캡이
  /// "23개 중 22개"로 조용히 바뀌므로, 이 목록에 없는 레이스가 생기면 한 번 더 묻는다.
  /// 기록이 없으면 null.
  Future<Set<String>?> loadKnownRaces() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_known)?.toSet();
  }

  Future<void> saveKnownRaces(Iterable<String> raceIds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_known, raceIds.toList());
  }

  /// 설문을 마쳤거나 건너뛴 적이 있는지. false 면 리캡 시작 전에 묻는다.
  Future<bool> isSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_done) ?? false;
  }

  /// 저장된 선택. 건너뛰었거나 아직 없으면 null.
  Future<WatchSelection?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final watched = prefs.getStringList(_watched);
    if (watched == null) return null;
    final favorite = prefs.getString(_favorite);
    return WatchSelection(
      watchedRaceIds: watched.toSet(),
      includeQualifying: prefs.getBool(_quali) ?? false,
      includePractice: prefs.getBool(_practice) ?? false,
      favoriteRaceId: favorite == null || favorite.isEmpty ? null : favorite,
      attendedRaceIds: (prefs.getStringList(_attended) ?? const []).toSet(),
    );
  }

  /// [selection] 이 null 이면 "건너뛰기"로 기록한다(관람 장면 없이 리캡 진행).
  Future<void> save(WatchSelection? selection) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_done, true);
    if (selection == null) {
      await prefs.remove(_watched);
      return;
    }
    await prefs.setStringList(_watched, selection.watchedRaceIds.toList());
    await prefs.setBool(_quali, selection.includeQualifying);
    await prefs.setBool(_practice, selection.includePractice);
    await prefs.setString(_favorite, selection.favoriteRaceId ?? '');
    await prefs.setStringList(_attended, selection.attendedRaceIds.toList());
  }
}
