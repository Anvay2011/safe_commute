import 'dart:async';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';

import '../utils/prefs_utils.dart';
import 'api_service.dart';
import 'audio_service.dart';
import 'location_service.dart';
import 'sms_service.dart';

class BackgroundService {
  static final FlutterBackgroundService _service = FlutterBackgroundService();
  static const String _notificationChannelId = 'safecommute_channel';

  static Future<void> initializeService() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      _notificationChannelId,
      'SafeCommute Background',
      description: 'Silent foreground service for safety tracking.',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
    );
    final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();
    await notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await _service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: _notificationChannelId,
        initialNotificationTitle: 'SafeCommute',
        initialNotificationContent: 'SafeCommute is running',
        foregroundServiceNotificationId: 9001,
      ),
      iosConfiguration: IosConfiguration(),
    );
  }

  static Future<void> start({
    required String sessionId,
    required List<String> contacts,
    required int checkinMinutes,
  }) async {
    await PrefsUtils.setActiveSession(
      sessionId: sessionId,
      startedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      checkinMinutes: checkinMinutes,
    );
    await _service.startService();
    _service.invoke('setConfig', <String, dynamic>{
      'sessionId': sessionId,
      'contacts': contacts,
      'checkinMinutes': checkinMinutes,
    });
  }

  static Future<void> stop() async {
    _service.invoke('stopService');
    await PrefsUtils.clearActiveSession();
  }

  static Future<bool> isRunning() => _service.isRunning();
}

@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
    service.setForegroundNotificationInfo(
      title: 'SafeCommute',
      content: 'SafeCommute is running',
    );
  }

  String? sessionId;
  List<String> contacts = <String>[];
  int heartbeatFailures = 0;
  Position? lastPosition;
  final AudioService audioService = AudioService();
  bool running = true;
  bool audioLoopStarted = false;

  Future<void> loadFromPrefs() async {
    final Map<String, dynamic> active = await PrefsUtils.getActiveSession();
    sessionId = active['sessionId'] as String?;
    contacts = await PrefsUtils.getTrustedContacts();
  }

  Future<void> tryFallbackSms() async {
    if (sessionId == null || contacts.isEmpty || lastPosition == null) return;
    final String name = await PrefsUtils.getUserName();
    final String msg =
        'SafeCommute ALERT: $name needs help. Last known location: https://maps.google.com/?q=${lastPosition!.latitude},${lastPosition!.longitude}';
    await SmsService.sendSms(numbers: contacts, message: msg);
  }

  Future<void> sendLocation() async {
    if (sessionId == null) return;
    final Position? pos = await LocationService.getCurrentLocation();
    if (pos == null) return;
    lastPosition = pos;
    await ApiService.postLocation(
      sessionId: sessionId!,
      lat: pos.latitude,
      lng: pos.longitude,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> sendHeartbeat() async {
    if (sessionId == null) return;
    final bool ok = await ApiService.postHeartbeat(
      sessionId: sessionId!,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    if (ok) {
      heartbeatFailures = 0;
      return;
    }
    heartbeatFailures += 1;
    if (heartbeatFailures >= 3) {
      await tryFallbackSms();
      heartbeatFailures = 0;
    }
  }

  Future<void> startAudioLoop() async {
    if (audioLoopStarted) return;
    audioLoopStarted = true;
    while (running) {
      if (sessionId == null) {
        await Future<void>.delayed(const Duration(seconds: 2));
        continue;
      }
      await audioService.recordAndUploadOneChunk(sessionId: sessionId!);
    }
  }

  await loadFromPrefs();

  service.on('setConfig').listen((event) {
    if (event == null) return;
    final dynamic incomingSessionId = event['sessionId'];
    final dynamic incomingContacts = event['contacts'];
    if (incomingSessionId is String && incomingSessionId.isNotEmpty) {
      sessionId = incomingSessionId;
    }
    if (incomingContacts is List) {
      contacts = incomingContacts.map((e) => e.toString()).toList();
    }
  });

  service.on('stopService').listen((event) async {
    running = false;
    await audioService.dispose();
    service.stopSelf();
  });

  await sendLocation();
  unawaited(startAudioLoop());
  Timer.periodic(const Duration(seconds: 30), (Timer timer) async {
    if (!running) {
      timer.cancel();
      return;
    }
    await sendLocation();
  });
  Timer.periodic(const Duration(seconds: 60), (Timer timer) async {
    if (!running) {
      timer.cancel();
      return;
    }
    await sendHeartbeat();
  });
}
