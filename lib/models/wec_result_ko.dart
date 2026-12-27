/// WEC 결과 표의 '시간/사유' 칸을 한국어로 옮긴다.
///
/// 서버는 위키백과 표의 영문 표기를 그대로 준다 — 시간·초 격차('+1.969')는 손대지 않고,
/// 랩 격차('+12 Laps')와 자주 나오는 리타이어 사유만 바꾼다. 사전에 없는 사유는 원문
/// 그대로 둔다(틀린 번역보다 원문이 낫다). 새 표기가 보이면 [_reasons] 에 한 줄 추가.
String wecResultTimeKo(String time) {
  final text = time.trim();
  if (text.isEmpty) return text;
  final laps = RegExp(
    r'^\+\s*(\d+)\s+Laps?$',
    caseSensitive: false,
  ).firstMatch(text);
  if (laps != null) return '+${laps.group(1)}랩';
  return _reasons[text.toLowerCase()] ?? text;
}

const Map<String, String> _reasons = {
  'accident': '사고',
  'accident damage': '사고 손상',
  'collision': '충돌',
  'collision damage': '충돌 손상',
  'crash': '사고',
  'damage': '차량 손상',
  'spin': '스핀',
  'mechanical': '기계 결함',
  'technical': '기술 결함',
  'engine': '엔진',
  'crack in engine': '엔진 균열',
  'gearbox': '기어박스',
  'transmission': '변속기',
  'driveshaft': '드라이브샤프트',
  'clutch': '클러치',
  'suspension': '서스펜션',
  'brakes': '브레이크',
  'steering': '스티어링',
  'power steering': '파워 스티어링',
  'hybrid': '하이브리드 계통',
  'hybrid system': '하이브리드 계통',
  'battery': '배터리',
  'electrical': '전기 계통',
  'electrics': '전기 계통',
  'electronics': '전자 계통',
  'sensor': '센서',
  'turbo': '터보',
  'exhaust': '배기 계통',
  'cooling': '냉각 계통',
  'overheating': '과열',
  'oil leak': '오일 누출',
  'oil pressure': '오일 압력',
  'water leak': '냉각수 누출',
  'fuel pressure': '연료 압력',
  'fuel system': '연료 계통',
  'hydraulics': '유압 계통',
  'power loss': '출력 저하',
  'loss of power': '출력 저하',
  'puncture': '펑처',
  'tyre': '타이어',
  'wheel': '휠',
  'fire': '화재',
  'retired': '리타이어',
  'withdrawn': '기권',
  'not classified': '완주 미인정',
  'disqualified': '실격',
  'did not start': '출발하지 못함',
  'did not finish': '리타이어',
};
