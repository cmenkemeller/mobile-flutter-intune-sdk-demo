import 'package:flutter/services.dart';

import 'flutter_ms_intune.dart';
import 'flutter_ms_intune_platform_interface.dart';

class MethodChannelFlutterMsIntune extends FlutterMsIntunePlatform {
  final _channel = const MethodChannel('flutter_ms_intune/channel');

  @override
  Future<void> initialize(AuthConfiguration config) async {
    await _invoke('initialize', config._toMap());
  }

  @override
  Future<IntuneAuthResult> signIn(List<String> scopes) async {
    final result = await _invoke('signIn', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  @override
  Future<IntuneAuthResult> acquireTokenSilent(List<String> scopes) async {
    final result = await _invoke('acquireTokenSilent', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  @override
  Future<IntuneAuthResult> acquireTokenForScopes(List<String> scopes) async {
    final result = await _invoke('acquireTokenForScopes', {'scopes': scopes});
    return IntuneAuthResult._fromMap(result as Map<Object?, Object?>);
  }

  @override
  Future<void> signOut() async {
    await _invoke('signOut', null);
  }

  @override
  Future<String?> getAccessToken() async {
    return _channel.invokeMethod<String>('getAccessToken');
  }

  @override
  Future<void> registerAccount({
    required String accessToken,
    String? refreshToken,
    required String username,
  }) async {
    await _invoke('registerAccount', {
      'accessToken': accessToken,
      if (refreshToken != null) 'refreshToken': refreshToken,
      'username': username,
    });
  }

  Future<Object?> _invoke(String method, Map<String, Object?>? args) async {
    try {
      return await _channel.invokeMethod<Object>(method, args);
    } on PlatformException catch (e) {
      throw IntuneException(e.code, e.message);
    }
  }
}
