import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/services/live_activity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('fmk/live_activity');
  final calls = <MethodCall>[];
  var enabled = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    enabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'setEnabled':
              enabled = (call.arguments as Map)['enabled'] == true;
              return null;
            case 'status':
              return {'enabled': enabled, 'supported': true, 'allowed': false};
            case 'startDemo':
              return false;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'opt-in remains distinct from OS permission; disabling is persisted',
    () async {
      await LiveActivityBridge.setEnabled(true);
      expect((await LiveActivityBridge.status())['enabled'], isTrue);
      expect((await LiveActivityBridge.status())['allowed'], isFalse);
      await LiveActivityBridge.setEnabled(false);
      expect((await LiveActivityBridge.status())['enabled'], isFalse);
      expect(calls.where((call) => call.method == 'start'), isEmpty);
    },
  );

  test('blocked demo is reported as not started', () async {
    expect(await LiveActivityBridge.debugStartDemo(), isFalse);
  });

  test('iOS does not receive Android status or demo calls', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await LiveActivityBridge.status(), isEmpty);
    expect(await LiveActivityBridge.debugStartDemo(), isFalse);
    await LiveActivityBridge.debugStop();
    expect(calls, isEmpty);
  });
}
