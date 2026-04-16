import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/background_service.dart';
import '../services/sms_service.dart';
import '../utils/prefs_utils.dart';
import '../utils/session_utils.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  bool _active = false;
  String? _sessionId;
  int _checkinMinutes = 15;
  List<String> _contacts = <String>[];
  Timer? _countdownTimer;
  Timer? _holdTimer;
  Duration _remaining = Duration.zero;
  bool _escalating = false;
  bool _escalateSent = false;
  bool _activating = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _holdTimer?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    _contacts = await PrefsUtils.getTrustedContacts();
    _checkinMinutes = await PrefsUtils.getCheckinMinutes();
    final Map<String, dynamic> activeSession = await PrefsUtils.getActiveSession();
    final bool prefActive = activeSession['isActive'] == true;
    final bool running = await BackgroundService.isRunning();
    if (prefActive && activeSession['sessionId'] != null) {
      final int startedAt = activeSession['startedAt'] as int? ?? DateTime.now().millisecondsSinceEpoch;
      final int mins = activeSession['checkinMinutes'] as int? ?? _checkinMinutes;
      final DateTime end = DateTime.fromMillisecondsSinceEpoch(startedAt).add(_sessionDuration(mins));
      final Duration remaining = end.difference(DateTime.now());
      if (remaining.isNegative || remaining == Duration.zero) {
        // Session expired while app was closed — discard it silently.
        await PrefsUtils.clearActiveSession();
        if (running) await BackgroundService.stop();
      } else {
        _sessionId = activeSession['sessionId'] as String;
        _checkinMinutes = mins;
        _remaining = remaining;
        _active = true;
        if (!running) {
          await BackgroundService.start(
            sessionId: _sessionId!,
            contacts: _contacts,
            checkinMinutes: _checkinMinutes,
          );
        }
        _startCountdown(end);
      }
    }
    if (mounted) setState(() {});
  }

  Duration _sessionDuration(int checkinMinutes) =>
      checkinMinutes == 0 ? const Duration(seconds: 30) : Duration(minutes: checkinMinutes);

  Future<void> _triggerEscalation() async {
    if (_escalateSent || _contacts.isEmpty) return;
    _escalateSent = true;
    final String name = await PrefsUtils.getUserName();
    try {
      await SmsService.sendSms(
        numbers: _contacts,
        message:
            'SafeCommute ALERT: $name has not confirmed their safety. This is an automated escalation alert. Please check on them immediately.',
      );
    } catch (_) {}
  }

  Future<void> _activate() async {
    if (_activating || _active) return;
    _activating = true;
    try {
      _contacts = await PrefsUtils.getTrustedContacts();
      _checkinMinutes = await PrefsUtils.getCheckinMinutes();
      final String name = await PrefsUtils.getUserName();
      final String sessionId = SessionUtils.generateSessionId();
      _sessionId = sessionId;
      _active = true;
      _escalating = false;
      _escalateSent = false;
      final DateTime end = DateTime.now().add(_sessionDuration(_checkinMinutes));
      _startCountdown(end);
      if (mounted) setState(() {});

      final bool started = await ApiService.startSession(
        sessionId: sessionId,
        contacts: _contacts,
        checkinMinutes: _checkinMinutes,
      );
      if (!started && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backend unreachable. Check BASE_URL/network.')),
        );
      }
      await BackgroundService.start(
        sessionId: sessionId,
        contacts: _contacts,
        checkinMinutes: _checkinMinutes,
      );
      final String link = '$BASE_URL/track/$sessionId';
      try {
        await SmsService.sendSms(
          numbers: _contacts,
          message: 'SafeCommute: $name has activated a safety alert. Track live: $link',
        );
      } catch (_) {}
    } finally {
      _activating = false;
    }
  }

  void _onPressDown() {
    if (_active || _activating) return;
    _holdTimer?.cancel();
    _holdTimer = Timer(const Duration(seconds: 3), _activate);
  }

  void _onPressEnd() {
    _holdTimer?.cancel();
  }

  void _startCountdown(DateTime end) {
    _countdownTimer?.cancel();
    void tick() {
      final Duration diff = end.difference(DateTime.now());
      final bool timerDone = (diff.isNegative || diff == Duration.zero) && _active;
      if (timerDone && !_escalating) {
        _triggerEscalation();
      }
      setState(() {
        _remaining = diff.isNegative ? Duration.zero : diff;
        _escalating = timerDone;
      });
    }

    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  Future<void> _cancelFlow() async {
    if (_cancelling) return;
    _cancelling = true;
    final String? sid = _sessionId;
    try {
      if (sid != null) {
        await ApiService.cancelSession(sessionId: sid);
      }
      await BackgroundService.stop();
      _countdownTimer?.cancel();
      setState(() {
        _active = false;
        _sessionId = null;
        _remaining = Duration.zero;
        _escalating = false;
        _escalateSent = false;
      });
    } finally {
      _cancelling = false;
    }
  }

  String _fmt(Duration d) {
    final int m = d.inMinutes.remainder(60);
    final int s = d.inSeconds.remainder(60);
    final int h = d.inHours;
    if (h > 0) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _openSettings() async {
    final bool? changed = await Navigator.of(context).pushNamed('/settings') as bool?;
    if (changed == true) {
      await _restore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SafeCommute'),
        actions: <Widget>[
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                GestureDetector(
                  onTapDown: (_) => _onPressDown(),
                  onTapUp: (_) => _onPressEnd(),
                  onTapCancel: _onPressEnd,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _active ? Colors.green.shade600 : Colors.black87,
                    ),
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Hold 3 seconds to activate',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 18),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (_active)
                  Text(
                    'Auto-escalate in ${_fmt(_remaining)}',
                    style: const TextStyle(fontSize: 15, color: Colors.black54),
                  ),
                if (_active) const SizedBox(height: 16),
                if (_active)
                  SizedBox(
                    width: 180,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _cancelling ? null : _cancelFlow,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.black87),
                      child: Text(
                        _cancelling ? 'Cancelling...' : "I'm safe",
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_active)
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.circle, size: 12, color: Colors.green),
                    SizedBox(width: 8),
                    Text('Active - tracking', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ),
          if (_escalating)
            Positioned.fill(
              child: Container(
                color: Colors.red.withValues(alpha: 0.85),
                child: const Center(
                  child: Text(
                    'Escalating automatically...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
