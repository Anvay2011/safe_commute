import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sms_service.dart';
import '../utils/prefs_utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<TextEditingController> _contacts = List<TextEditingController>.generate(
    3,
    (_) => TextEditingController(),
  );
  final TextEditingController _nameController = TextEditingController();
  int _checkin = 15;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController c in _contacts) {
      c.dispose();
    }
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final List<String> contacts = await PrefsUtils.getTrustedContacts();
    for (int i = 0; i < _contacts.length; i++) {
      _contacts[i].text = i < contacts.length ? contacts[i] : '+91';
    }
    _nameController.text = await PrefsUtils.getUserName();
    _checkin = await PrefsUtils.getCheckinMinutes();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  bool _isIndianNumber(String value) => RegExp(r'^\+91[6-9]\d{9}$').hasMatch(value.trim());

  Future<void> _save() async {
    final List<String> contacts = _contacts.map((e) => e.text.trim()).toList();
    final String name = _nameController.text.trim();
    if (name.isEmpty || !contacts.every(_isIndianNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid details before saving.')),
      );
      return;
    }
    setState(() => _saving = true);
    await PrefsUtils.setTrustedContacts(contacts);
    await PrefsUtils.setCheckinMinutes(_checkin);
    await PrefsUtils.setUserName(name);
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop(true);
  }

  Future<void> _sendTest() async {
    final String number = _contacts.first.text.trim();
    final String name = _nameController.text.trim().isEmpty ? 'User' : _nameController.text.trim();
    if (!_isIndianNumber(number)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contact 1 must be a valid +91 number for test SMS.')),
      );
      return;
    }
    try {
      await SmsService.sendSms(
        numbers: <String>[number],
        message: 'SafeCommute TEST: This is a test alert from $name.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test SMS sent.')),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'SMS failed (${e.code}). Emulator often cannot send real SMS. Use a physical Android phone with SIM.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to send test SMS. Use a physical Android phone with SIM for real SMS tests.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Your Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < _contacts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _contacts[i],
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Trusted Contact ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            DropdownButtonFormField<int>(
              initialValue: _checkin,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Check-in duration',
              ),
              items: const <int>[0, 5, 10, 15, 30]
                  .map((int v) => DropdownMenuItem<int>(
                        value: v,
                        child: Text(v == 0 ? '30 sec (test)' : '$v minutes'),
                      ))
                  .toList(),
              onChanged: (int? v) {
                if (v != null) setState(() => _checkin = v);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sendTest,
                    child: const Text('Test alert'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving...' : 'Save'),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}
