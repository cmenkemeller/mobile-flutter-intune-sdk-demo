import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_ms_intune/flutter_ms_intune.dart';
import 'package:flutter_ms_intune/flutter_ms_intune_platform_interface.dart';
import 'package:flutter_ms_intune/flutter_ms_intune_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockFlutterMsIntunePlatform
    with MockPlatformInterfaceMixin
    implements FlutterMsIntunePlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');
}

void main() {
  final FlutterMsIntunePlatform initialPlatform = FlutterMsIntunePlatform.instance;

  test('$MethodChannelFlutterMsIntune is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelFlutterMsIntune>());
  });

  test('getPlatformVersion', () async {
    FlutterMsIntune flutterMsIntunePlugin = FlutterMsIntune();
    MockFlutterMsIntunePlatform fakePlatform = MockFlutterMsIntunePlatform();
    FlutterMsIntunePlatform.instance = fakePlatform;

    expect(await flutterMsIntunePlugin.getPlatformVersion(), '42');
  });
}
