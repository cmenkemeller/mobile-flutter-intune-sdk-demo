import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_ms_intune/flutter_ms_intune.dart';
import 'package:flutter_ms_intune/flutter_ms_intune_platform_interface.dart';
import 'package:flutter_ms_intune/flutter_ms_intune_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockFlutterMsIntunePlatform
    with MockPlatformInterfaceMixin
    implements FlutterMsIntunePlatform {
  bool initializeCalled = false;

  @override
  Future<void> initialize(AuthConfiguration config) async {
    initializeCalled = true;
  }

  @override
  Future<IntuneAuthResult> signIn(List<String> scopes) async {
    return IntuneAuthResult(
      accessToken: 'test-token',
      expiresOn: DateTime.fromMillisecondsSinceEpoch(0),
      username: 'user@example.com',
    );
  }

  @override
  Future<IntuneAuthResult> acquireTokenSilent(List<String> scopes) =>
      signIn(scopes);

  @override
  Future<IntuneAuthResult> acquireTokenForScopes(List<String> scopes) =>
      signIn(scopes);

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> getAccessToken() async => 'test-token';

  @override
  Future<void> registerAccount({
    required String accessToken,
    String? refreshToken,
    required String username,
  }) async {}
}

void main() {
  final FlutterMsIntunePlatform initialPlatform =
      FlutterMsIntunePlatform.instance;

  test('$MethodChannelFlutterMsIntune is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelFlutterMsIntune>());
  });

  test('signIn returns the result from the platform implementation',
      () async {
    FlutterMsIntunePlatform.instance = MockFlutterMsIntunePlatform();

    final result = await FlutterMsIntune.signIn(['scope1']);
    expect(result.accessToken, 'test-token');
    expect(result.username, 'user@example.com');
  });
}
