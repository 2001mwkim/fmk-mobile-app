/// WEC 라운드 상세에 쓰는 서킷 정보(번들, 네트워크 없음).
///
/// 키는 라운드 id 에서 `wec-<연도>-` 를 뗀 꼬리(`wec-2027-spa` → `spa`)라 시즌이 바뀌어도
/// 그대로 쓴다. 지도는 F1 과 겹치는 서킷이면 기존 `assets/circuits/*.svg` 를 다시 쓰고,
/// 이몰라·후지는 F1DB(CC BY 4.0)의 `white-outline/imola-3`·`fuji-2` 를 `wec-*.svg` 로
/// 넣었다(2026-12-27 — 다른 F1 지도와 같은 출처·같은 형식).
///
/// **르망은 출처가 다르다**: F1DB 에 있는 건 1967 프랑스 GP 의 부가티 서킷(4.4km)이지
/// 24시가 쓰는 사르트 서킷(13.6km)이 아니라서, 위키미디어 공용의 "Circuit de la Sarthe
/// track map.svg"(Will Pittenger, **CC BY-SA 3.0**)에서 서킷 한 줄만 뽑아 같은 형식으로
/// 바꿨다(`wec-le-mans.svg`, 파일 머리 주석에 출처). 저작자 표시가 조건이라 화면의 지도
/// 아래에 [mapCredit] 을 글자로 적는다 — 지우지 말 것. 길이·코너 수는 F1DB 와 대조했다
/// (르망 제외).
class WecCircuitInfo {
  const WecCircuitInfo({
    required this.placeKo,
    required this.lengthKm,
    required this.turns,
    required this.raceLength,
    this.svgKey,
    this.mapCredit,
  });

  /// '루사일, 카타르'.
  final String placeKo;
  final String lengthKm;
  final int turns;

  /// 레이스 길이 표기 — '6시간', '24시간', '1812km'.
  final String raceLength;

  /// `assets/circuits/<svgKey>.svg`. 없으면 지도를 그리지 않는다.
  final String? svgKey;

  /// 지도의 저작자 표시(라이선스가 요구하는 지도만). 화면이 지도 아래에 적는다.
  final String? mapCredit;

  String? get assetPath =>
      svgKey == null ? null : 'assets/circuits/$svgKey.svg';
}

const Map<String, WecCircuitInfo> _wecCircuits = {
  'qatar': WecCircuitInfo(
    placeKo: '루사일, 카타르',
    lengthKm: '5.419',
    turns: 16,
    // 1812km 또는 10시간 중 먼저 닿는 쪽에서 끝난다.
    raceLength: '1812km',
    svgKey: 'qatar-2026',
  ),
  'imola': WecCircuitInfo(
    placeKo: '이몰라, 이탈리아',
    lengthKm: '4.909',
    turns: 19,
    raceLength: '6시간',
    svgKey: 'wec-imola',
  ),
  'silverstone': WecCircuitInfo(
    placeKo: '실버스톤, 영국',
    lengthKm: '5.891',
    turns: 18,
    raceLength: '6시간',
    svgKey: 'great-britain-2026',
  ),
  'spa': WecCircuitInfo(
    placeKo: '스타벨로, 벨기에',
    lengthKm: '7.004',
    turns: 19,
    raceLength: '6시간',
    svgKey: 'belgium-2026',
  ),
  'le-mans': WecCircuitInfo(
    placeKo: '르망, 프랑스',
    lengthKm: '13.626',
    turns: 38,
    raceLength: '24시간',
    svgKey: 'wec-le-mans',
    // 출처(위키미디어 공용)는 파일 머리 주석에 — 화면엔 한 줄에 들어가게 짧게.
    mapCredit: '지도 Will Pittenger · CC BY-SA 3.0 · 윤곽만 사용',
  ),
  'sao-paulo': WecCircuitInfo(
    placeKo: '상파울루, 브라질',
    lengthKm: '4.309',
    turns: 15,
    raceLength: '6시간',
    svgKey: 'brazil-2026',
  ),
  'cota': WecCircuitInfo(
    placeKo: '오스틴, 미국',
    lengthKm: '5.513',
    turns: 20,
    raceLength: '6시간',
    svgKey: 'united-states-2026',
  ),
  'fuji': WecCircuitInfo(
    placeKo: '오야마, 일본',
    lengthKm: '4.563',
    turns: 16,
    raceLength: '6시간',
    svgKey: 'wec-fuji',
  ),
  'bahrain': WecCircuitInfo(
    placeKo: '사키르, 바레인',
    lengthKm: '5.412',
    turns: 15,
    raceLength: '8시간',
    svgKey: 'bahrain-2027',
  ),
};

/// 라운드 id(`wec-2027-spa`)의 서킷 정보. 모르는 서킷이면 null.
WecCircuitInfo? wecCircuitInfo(String roundId) =>
    _wecCircuits[roundId.replaceFirst(RegExp(r'^wec-\d{4}-'), '')];
