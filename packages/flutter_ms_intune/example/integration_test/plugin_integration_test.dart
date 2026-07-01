// This is a basic Flutter integration test.
//
// Since integration tests run in a full Flutter application, they can interact
// with the host side of a plugin implementation, unlike Dart unit tests.
//
// For more information about Flutter integration tests, please see
// https://flutter.dev/to/integration-testing

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:flutter_ms_intune/flutter_ms_intune.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('initialize completes and no account is signed in yet',
      (WidgetTester tester) async {
    await FlutterMsIntune.initialize(const AuthConfiguration(
      clientId: 'test-client-id',
      tenantId: 'test-tenant-id',
      androidRedirectUri:
          'msauth://com.example.flutter_ms_intune_example/signature',
      iosRedirectUri: 'msauth.com.example.flutterMsIntuneExample://auth',
    ));

    expect(await FlutterMsIntune.getAccessToken(), isNull);
  });
}
