import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 2027 시즌 드라이버 코드(TLA) 기준 매핑 모음(지난 시즌 드라이버 포함).
///
/// 라이브 UI(순위 패널/홈 카드)와 Android 홈 위젯이 함께 쓴다.
/// 시즌 라인업·이적이 생기면 이 파일만 갱신하면 된다.

/// 드라이버 코드 → 한글 이름.
const Map<String, String> driverNameKoByCode = {
  'NOR': '랜도 노리스',
  'PIA': '오스카 피아스트리',
  'VER': '막스 베르스타펜',
  'TSU': '유키 츠노다',
  'LEC': '샤를 르클레르',
  'HAM': '루이스 해밀턴',
  'RUS': '조지 러셀',
  'ANT': '키미 안토넬리',
  'SAI': '카를로스 사인츠',
  'ALB': '알렉산더 알본',
  'ALO': '페르난도 알론소',
  'STR': '랜스 스트롤',
  'GAS': '피에르 가슬리',
  'COL': '프랑코 콜라핀토',
  'OCO': '에스테반 오콘',
  'BEA': '올리버 베어먼',
  'HAD': '아이작 하자르',
  'LAW': '리암 로슨',
  'HUL': '니코 휠켄베르크',
  'BOR': '가브리엘 보르톨레토',
  'BOT': '발테리 보타스',
  'PER': '세르히오 페레즈',
  'LIN': '아비드 린드블라드',
  // 2027 하스 — 오콘 자리에 풀타임 승격(2026 막판 네 경기는 대체 출전).
  'CAM': '하파엘 카마라',
};

/// 드라이버 코드 → 영문 이름(위젯 MY DRIVER 표기용 — 한글 이름은 위젯의
/// 좁은 폭에서 길어지고, 팬 문화에서 TLA/영문 표기가 더 "굿즈" 느낌이다).
/// 서버 순위의 driverEn 은 'Carlos Sainz Jr.' 처럼 표기가 흔들려 앱이 고정한다.
const Map<String, String> driverNameEnByCode = {
  'NOR': 'Lando Norris',
  'PIA': 'Oscar Piastri',
  'VER': 'Max Verstappen',
  'TSU': 'Yuki Tsunoda',
  'LEC': 'Charles Leclerc',
  'HAM': 'Lewis Hamilton',
  'RUS': 'George Russell',
  'ANT': 'Kimi Antonelli',
  'SAI': 'Carlos Sainz',
  'ALB': 'Alexander Albon',
  'ALO': 'Fernando Alonso',
  'STR': 'Lance Stroll',
  'GAS': 'Pierre Gasly',
  'COL': 'Franco Colapinto',
  'OCO': 'Esteban Ocon',
  'BEA': 'Oliver Bearman',
  'HAD': 'Isack Hadjar',
  'LAW': 'Liam Lawson',
  'HUL': 'Nico Hülkenberg',
  'BOR': 'Gabriel Bortoleto',
  'BOT': 'Valtteri Bottas',
  'PER': 'Sergio Pérez',
  'LIN': 'Arvid Lindblad',
  'CAM': 'Rafael Câmara',
};

/// 2027 그리드에 없는 드라이버. 지난 시즌 결과·순위·라이브 기록에 이름과 팀
/// 컬러가 나와야 해서 위 맵에서는 지우지 않고, **새로 고르는 목록**(MY PICKS
/// 선택기의 '순위에 없는 드라이버' 덧붙임)에서만 뺀다. 순위 데이터에 있는 동안
/// (개막전 전까지 2026 최종 순위)은 순위 행으로 그대로 보인다.
const Set<String> formerDriverCodes = {
  'TSU', // 2026 레드불 대체 출전 세 경기
  'OCO', // 2026 을 끝으로 하스를 떠남, 2027 시트 없음
};

/// 한글 이름 → 드라이버 코드(역방향). 순위 데이터(driverKo)와 MY DRIVER
/// 저장값(코드)을 잇는 데 쓴다.
final Map<String, String> driverCodeByNameKo = {
  for (final entry in driverNameKoByCode.entries) entry.value: entry.key,
};

/// 드라이버 코드의 영문 이름. 매핑에 없으면 [fallback].
String driverNameEn(String code, String fallback) {
  return driverNameEnByCode[code.trim().toUpperCase()] ?? fallback;
}

/// 웹 driverAccentColor 매핑(드라이버 코드 → 팀 컬러). 노란색은 사용하지 않는다.
const Map<String, int> _driverAccent = {
  'NOR': 0xFFFF8700,
  'PIA': 0xFFFF8700,
  'VER': 0xFF1E41FF,
  // 츠노다는 2026 정규 라인업(standings.dart 22명)에 없지만 레드불 대체 출전으로
  // 세 경기를 뛰었다. 그 경기들의 결과·라이브 기록에서 색이 빠지므로 지우지 말 것.
  'TSU': 0xFF1E41FF,
  'LEC': 0xFFE80020,
  'HAM': 0xFFE80020,
  'RUS': 0xFF00D2BE,
  'ANT': 0xFF00D2BE,
  'SAI': 0xFF00A3FF,
  'ALB': 0xFF00A3FF,
  'ALO': 0xFF229971,
  'STR': 0xFF229971,
  'GAS': 0xFFFF87BC,
  'COL': 0xFFFF87BC,
  'OCO': 0xFFF4F4F4,
  'BEA': 0xFFF4F4F4,
  // 하자르는 2026 시즌 레드불 레이싱 — standings.dart 소속과 맞춘다.
  // 레이싱 불스(0xFF6CC3FF)로 남아 있어서 순위 화면(teamKo 기준)은 레드불 파랑,
  // 라이브 센터·홈·위젯(TLA 기준)은 하늘색으로 갈렸다.
  'HAD': 0xFF1E41FF,
  'LAW': 0xFF6CC3FF,
  'HUL': 0xFF4B5563, // 아우디(2026) — 순위 페이지와 동일한 짙은 회색
  'BOR': 0xFF4B5563,
  'BOT': 0xFFD4AF37, // 캐딜락(2026) — team_colors.dart 와 동일
  'PER': 0xFFD4AF37,
  'LIN': 0xFF6CC3FF, // 레이싱 불스
  'CAM': 0xFFF4F4F4, // 하스
};

/// 드라이버 코드의 팀 컬러 액센트. 매핑에 없으면 muted 회색.
Color liveDriverAccent(String code) =>
    Color(_driverAccent[code] ?? AppColors.muted.toARGB32());

/// FP1 대체 출전(루키·리저브) 드라이버 코드 → 한글 이름.
///
/// [driverNameKoByCode] 와 분리한 이유: 그 맵은 정규 라인업 목록으로도 쓰여서
/// (MY PICKS 선택기, 위젯·Live Activity 이름표) 여기 넣으면 선택지에 섞인다.
/// 표시용 조회([driverNameKo], 레이스 컨트롤 번역)에서만 대비로 쓴다.
/// 서버 쪽 같은 목록은 자매 저장소 lib/standingsNames.ts.
const Map<String, String> reserveDriverNameKoByCode = {
  'ARO': '폴 아론',
  'BEG': '디노 베가노비치',
  'BRO': '루크 브라우닝',
  'CRA': '잭 크로퍼드',
  'FOR': '레오나르도 포르나롤리',
  'HER': '콜턴 허타',
  'HIR': '료 히라카와',
  'IWA': '아유무 이와사',
  'MIN': '가브리엘레 미니',
  'SLA': '프레디 슬레이터',
  'TSO': '니콜라 촐로프',
  'VES': '프레데릭 베스티',
};

/// 드라이버 코드의 한글 이름. 매핑에 없으면 [fallback](원문 이름 등)을 쓴다.
String driverNameKo(String code, String fallback) {
  final key = code.trim().toUpperCase();
  return driverNameKoByCode[key] ?? reserveDriverNameKoByCode[key] ?? fallback;
}
