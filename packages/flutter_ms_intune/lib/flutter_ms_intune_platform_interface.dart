import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'flutter_ms_intune.dart';
import 'flutter_ms_intune_method_channel.dart';

abstract class FlutterMsIntunePlatform extends PlatformInterface {
  FlutterMsIntunePlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterMsIntunePlatform _instance = MethodChannelFlutterMsIntune();

  static FlutterMsIntunePlatform get instance => _instance;

  static set instance(FlutterMsIntunePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> initialize(AuthConfiguration config) {
    throw UnimplementedError('initialize() has not been implemented.');
  }

  Future<IntuneAuthResult> signIn(List<String> scopes) {
    throw UnimplementedError('signIn() has not been implemented.');
  }

  Future<IntuneAuthResult> acquireTokenSilent(List<String> scopes) {
    throw UnimplementedError('acquireTokenSilent() has not been implemented.');
  }

  Future<IntuneAuthResult> acquireTokenForScopes(List<String> scopes) {
    throw UnimplementedError('acquireTokenForScopes() has not been implemented.');
  }

  Future<void> signOut() {
    throw UnimplementedError('signOut() has not been implemented.');
  }

  Future<String?> getAccessToken() {
    throw UnimplementedError('getAccessToken() has not been implemented.');
  }

  Future<void> registerAccount({
    required String accessToken,
    String? refreshToken,
    required String username,
  }) {
    throw UnimplementedError('registerAccount() has not been implemented.');
  }
}
