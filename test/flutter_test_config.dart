import 'dart:async';

import 'package:fmk_app/models/display_time.dart';

/// 모든 테스트의 표시 시간대를 KST 로 고정한다. 앱은 기기 시간대로 시각을 그리는데
/// CI 는 UTC, 개발 머신은 KST 라 고정하지 않으면 같은 테스트가 다르게 나온다.
/// 다른 시간대 동작은 각 테스트가 `debugDisplayUtcOffset` 을 바꿔 확인한다.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugDisplayUtcOffset = const Duration(hours: 9);
  await testMain();
}
