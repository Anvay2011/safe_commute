import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'screens/main_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'services/background_service.dart';
import 'utils/prefs_utils.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundService.initializeService();
  runApp(const SafeCommuteApp());
}

class SafeCommuteApp extends StatelessWidget {
  const SafeCommuteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SafeCommute',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      routes: <String, WidgetBuilder>{
        '/main': (_) => const MainScreen(),
        '/settings': (_) => const SettingsScreen(),
      },
      home: const PermissionGate(),
    );
  }
}

class PermissionGate extends StatefulWidget {
  const PermissionGate({super.key});

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionStep {
  const _PermissionStep(this.permission, this.title, this.body);
  final Permission permission;
  final String title;
  final String body;
}

class _PermissionGateState extends State<PermissionGate> {
  int _index = 0;
  bool _done = false;

  final List<_PermissionStep> _steps = const <_PermissionStep>[
    _PermissionStep(
      Permission.locationWhenInUse,
      'Location Access',
      'SafeCommute needs location to share live updates during an alert.',
    ),
    _PermissionStep(
      Permission.locationAlways,
      'Background Location',
      'SafeCommute must keep tracking even when the app is closed or screen is off.',
    ),
    _PermissionStep(
      Permission.microphone,
      'Microphone Access',
      'SafeCommute records ambient audio chunks during active alerts.',
    ),
    _PermissionStep(
      Permission.sms,
      'SMS Access',
      'SafeCommute sends emergency and fallback messages to trusted contacts.',
    ),
    _PermissionStep(
      Permission.phone,
      'Phone State Access',
      'SafeCommute requires phone state permission for reliable SMS delivery on Android.',
    ),
  ];

  Future<void> _requestCurrent() async {
    final Permission p = _steps[_index].permission;
    PermissionStatus status = await p.request();
    while (!status.isGranted) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text('Permission Required'),
          content: const Text('This permission is required for safety workflows. Please allow it to continue.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
      status = await p.request();
    }
    if (!mounted) return;
    if (_index == _steps.length - 1) {
      setState(() => _done = true);
      return;
    }
    setState(() => _index += 1);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return FutureBuilder<bool>(
        future: PrefsUtils.isFirstLaunchDone(),
        builder: (BuildContext context, AsyncSnapshot<bool> snap) {
          if (!snap.hasData) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return snap.data == true ? const MainScreen() : const OnboardingScreen();
        },
      );
    }
    final _PermissionStep step = _steps[_index];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(step.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(step.body, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _requestCurrent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('Allow (${_index + 1}/${_steps.length})'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
