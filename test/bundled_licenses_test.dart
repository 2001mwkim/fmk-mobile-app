import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fmk_app/main.dart';

// 번들 글꼴·국기의 라이선스 전문이 '오픈소스 라이선스' 화면에 실리는지.
// Pretendard(SIL OFL 1.1)는 배포 시 전문 동봉이 조건이라 빠지면 안 된다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Pretendard 와 flag-icons 라이선스 전문을 등록한다', () async {
    registerBundledLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    String textOf(String package) => entries
        .where((entry) => entry.packages.contains(package))
        .expand((entry) => entry.paragraphs)
        .map((paragraph) => paragraph.text)
        .join('\n');

    expect(textOf('Pretendard'), contains('SIL OPEN FONT LICENSE'));
    expect(textOf('Pretendard'), contains('Kil Hyung-jin'));
    expect(textOf('flag-icons'), contains('MIT'));
  });
}
