/// 화면에 쓰는 시각의 시간대.
///
/// 2026-12 까지는 모든 표시 시각이 KST 고정이었다. 해외에 사는 한국어 사용자가
/// 매번 시차를 계산해야 해서 **기기 시간대**로 바꿨다 — 한국에 있는 기기는 전과
/// 똑같이 KST 로 보인다. 세션의 실제 시각은 `getSessionDate` 가 돌려주는 절대
/// 시각이고, 여기 함수들은 그것을 어떤 벽시계로 읽을지만 정한다. 카운트다운·알림
/// 예약·세션 진행 판정은 절대 시각을 쓰므로 영향이 없다.
library;

/// 테스트가 표시 시간대를 고정하는 값(UTC 오프셋). 운영 코드는 건드리지 않는다.
/// `test/flutter_test_config.dart` 가 KST 로 고정해 CI(UTC)와 개발 머신(KST)의
/// 결과를 맞춘다.
Duration? debugDisplayUtcOffset;

/// [instant] 를 표시용 벽시계 시각으로 바꾼다(연·월·일·시·분만 읽을 것).
DateTime toDisplayTime(DateTime instant) {
  final fixed = debugDisplayUtcOffset;
  return fixed == null ? instant.toLocal() : instant.toUtc().add(fixed);
}

/// [instant] 시점의 표시 시간대 UTC 오프셋(서머타임 반영).
Duration displayUtcOffset([DateTime? instant]) =>
    debugDisplayUtcOffset ??
    (instant ?? DateTime.now()).toLocal().timeZoneOffset;

/// 표시 시간대가 한국 시간과 같은지(UTC+9).
bool isDisplayKst([DateTime? instant]) =>
    displayUtcOffset(instant) == const Duration(hours: 9);

/// 시각 옆에 붙이는 짧은 시간대 표기. 'KST', 그 밖엔 'UTC+2'·'UTC-3:30'·'UTC'.
String displayZoneLabel([DateTime? instant]) {
  final offset = displayUtcOffset(instant);
  if (offset == const Duration(hours: 9)) return 'KST';
  if (offset == Duration.zero) return 'UTC';
  final minutes = offset.inMinutes.abs();
  final sign = offset.isNegative ? '-' : '+';
  final rest = minutes % 60;
  return rest == 0
      ? 'UTC$sign${minutes ~/ 60}'
      : 'UTC$sign${minutes ~/ 60}:${rest.toString().padLeft(2, '0')}';
}

/// 문장에 쓰는 시간대 이름. '한국시간' 또는 '현지 시간(UTC+2)'.
String displayZoneNameKo([DateTime? instant]) => isDisplayKst(instant)
    ? '한국시간'
    : '현지 시간(${displayZoneLabel(instant)})';

const List<String> _weekdaysKo = ['월', '화', '수', '목', '금', '토', '일'];

/// 표시 시간대 기준 요일 한 글자.
String displayWeekdayKo(DateTime instant) =>
    _weekdaysKo[toDisplayTime(instant).weekday - 1];

/// '3.12 금'.
String formatDisplayDate(DateTime instant) {
  final t = toDisplayTime(instant);
  return '${t.month}.${t.day} ${_weekdaysKo[t.weekday - 1]}';
}

/// '20:30'.
String formatDisplayTime(DateTime instant) {
  final t = toDisplayTime(instant);
  return '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
}
