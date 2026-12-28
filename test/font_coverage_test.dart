import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 앱에 싣는 Pretendard 는 한글 일부만 남긴 축소본이다(`tool/subset_fonts.py`).
/// 앱 문구에 축소본에 없는 음절이 들어가면 그 글자만 기기 기본 글꼴로 그려져
/// 화면에 다른 글꼴이 섞인다 — 그 전에 여기서 잡는다.
/// 실패하면 `python tool/subset_fonts.py` 를 다시 돌린다(새 음절을 포함해 다시 만든다).
void main() {
  bool isHangul(int rune) => rune >= 0xAC00 && rune <= 0xD7A3;

  test('앱 문구의 한글 음절은 모두 축소 폰트에 들어 있다', () {
    final kept = File('tool/font_hangul_set.txt').readAsStringSync().runes.toSet();
    expect(kept.length, greaterThan(3000));

    final missing = <String, Set<String>>{};
    final roots = [Directory('lib'), Directory('assets')];
    for (final root in roots) {
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File) continue;
        final path = entity.path.replaceAll('\\', '/');
        if (!path.endsWith('.dart') &&
            !path.endsWith('.json') &&
            !path.endsWith('.svg')) {
          continue;
        }
        for (final rune in entity.readAsStringSync().runes) {
          if (isHangul(rune) && !kept.contains(rune)) {
            (missing[path] ??= {}).add(String.fromCharCode(rune));
          }
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason: '축소 폰트에 없는 음절 — python tool/subset_fonts.py 를 다시 돌릴 것',
    );
  });

  test('축소본이 원본보다 작고, 원본은 앱에 실리지 않는 곳에 있다', () {
    for (final weight in [
      'Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black', //
    ]) {
      final bundled = File('assets/fonts/Pretendard-$weight.otf');
      final source = File('tool/fonts_src/Pretendard-$weight.otf');
      expect(bundled.existsSync(), isTrue, reason: weight);
      expect(source.existsSync(), isTrue, reason: weight);
      expect(bundled.lengthSync(), lessThan(source.lengthSync() * 0.7));
    }
  });
}
