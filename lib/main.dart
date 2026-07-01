import 'package:flutter/material.dart';
import 'package:flutter_intune_mam/flutter_intune_mam.dart';
import 'config/app_config.dart';
import 'services/auth_service.dart';
import 'screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FlutterIntuneMAM.initialize(AuthConfiguration(
    clientId: AppConfig.clientId,
    tenantId: AppConfig.tenantId,
    androidRedirectUri: AppConfig.androidRedirectUri,
    iosRedirectUri: AppConfig.iosRedirectUri,
  ));

  runApp(const SharePointViewerApp());
}

class SharePointViewerApp extends StatelessWidget {
  const SharePointViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();

    return MaterialApp(
      title: 'SharePoint Viewer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0078D4),
        useMaterial3: true,
      ),
      home: LoginScreen(authService: authService),
    );
  }
}
