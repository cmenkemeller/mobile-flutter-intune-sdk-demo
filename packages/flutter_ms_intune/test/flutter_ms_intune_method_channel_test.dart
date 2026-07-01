import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_ms_intune/flutter_ms_intune.dart';
import 'package:flutter_ms_intune/flutter_ms_intune_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelFlutterMsIntune();
  const channel = MethodChannel('flutter_ms_intune/channel');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      calls.add(methodCall);
      switch (methodCall.method) {
        case 'getAccessToken':
          return 'test-token';
        case 'signIn':
        case 'acquireTokenSilent':
        case 'acquireTokenForScopes':
          return {
            'accessToken': 'test-token',
            'expiresOn': 0,
            'username': 'user@example.com',
          };
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('initialize forwards the config to the platform channel', () async {
    await platform.initialize(const AuthConfiguration(
      clientId: 'client-id',
      tenantId: 'tenant-id',
      androidRedirectUri: 'msauth://android',
      iosRedirectUri: 'msauth.bundle://auth',
    ));

    expect(calls.single.method, 'initialize');
    expect(calls.single.arguments, {
      'clientId': 'client-id',
      'tenantId': 'tenant-id',
      'androidRedirectUri': 'msauth://android',
      'iosRedirectUri': 'msauth.bundle://auth',
    });
  });

  test('signIn returns a parsed IntuneAuthResult', () async {
    final result = await platform.signIn(['scope1']);
    expect(result.accessToken, 'test-token');
    expect(result.username, 'user@example.com');
  });

  test('getAccessToken forwards to the channel', () async {
    expect(await platform.getAccessToken(), 'test-token');
  });

  test('signOut forwards to the channel', () async {
    await platform.signOut();
    expect(calls.single.method, 'signOut');
  });
}
