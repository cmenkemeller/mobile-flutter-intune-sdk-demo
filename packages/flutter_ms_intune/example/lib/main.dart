import 'package:flutter/material.dart';
import 'package:flutter_ms_intune/flutter_ms_intune.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String _status = 'Not initialized';
  IntuneAuthResult? _authResult;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await FlutterMsIntune.initialize(const AuthConfiguration(
        clientId: 'YOUR_CLIENT_ID',
        tenantId: 'YOUR_TENANT_ID',
        androidRedirectUri: 'msauth://com.example.flutter_ms_intune_example/signature',
        iosRedirectUri: 'msauth.com.example.flutterMsIntuneExample://auth',
      ));
      if (!mounted) return;
      setState(() => _status = 'Initialized — ready to sign in');
    } on IntuneException catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Initialize failed: $e');
    }
  }

  Future<void> _signIn() async {
    try {
      final result = await FlutterMsIntune.signIn(['User.Read']);
      if (!mounted) return;
      setState(() {
        _authResult = result;
        _status = 'Signed in as ${result.username}';
      });
    } on IntuneException catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Sign in failed: $e');
    }
  }

  Future<void> _signOut() async {
    await FlutterMsIntune.signOut();
    if (!mounted) return;
    setState(() {
      _authResult = null;
      _status = 'Signed out';
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('flutter_ms_intune example')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_status, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                if (_authResult == null)
                  ElevatedButton(
                    onPressed: _signIn,
                    child: const Text('Sign in'),
                  )
                else
                  ElevatedButton(
                    onPressed: _signOut,
                    child: const Text('Sign out'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
