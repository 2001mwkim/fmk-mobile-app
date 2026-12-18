import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/driver_bios.dart';
import 'package:fmk_app/data/drivers.dart';
import 'package:fmk_app/data/standing_profiles.dart';

/// 2027 라인업(2026-11-26 그리드 확정): 바뀐 자리는 하스의 오콘 → 카마라 하나.
const _grid2027 = [
  'NOR', 'PIA', 'RUS', 'ANT', 'VER', 'HAD', 'LEC', 'HAM', 'ALB', 'SAI', 'LAW',
  'LIN', 'ALO', 'STR', 'BEA', 'CAM', 'HUL', 'BOR', 'GAS', 'COL', 'PER', 'BOT',
];

void main() {
  test('2027 그리드 22명은 이름·영문명·팀 컬러·프로필을 모두 갖는다', () {
    expect(_grid2027.toSet().length, 22);
    for (final code in _grid2027) {
      expect(driverNameKoByCode[code], isNotNull, reason: code);
      expect(driverNameEnByCode[code], isNotNull, reason: code);
      expect(driverBiosByCode[code], isNotNull, reason: code);
      expect(driverProfilesByCode[code], isNotNull, reason: code);
      expect(formerDriverCodes.contains(code), isFalse, reason: code);
    }
  });

  test('카마라는 정규 라인업으로 옮겨졌고 하스 색을 쓴다', () {
    expect(driverNameKo('CAM', ''), '하파엘 카마라');
    expect(reserveDriverNameKoByCode.containsKey('CAM'), isFalse);
    expect(liveDriverAccent('CAM'), liveDriverAccent('BEA'));
    expect(driverBiosByCode['CAM']!.number, 50);
  });

  test('그리드를 떠난 드라이버도 지난 시즌 기록용 이름은 남는다', () {
    // 정규 라인업 맵 = 2027 그리드 + 떠난 드라이버(지난 결과 표시용).
    expect(
      driverNameKoByCode.keys.toSet(),
      {..._grid2027, ...formerDriverCodes},
    );
    expect(driverNameKo('OCO', ''), '에스테반 오콘');
    expect(driverCodeByNameKo['에스테반 오콘'], 'OCO');
  });
}
