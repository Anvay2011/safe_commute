import 'package:flutter/material.dart';

import '../utils/prefs_utils.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final List<TextEditingController> _controllers = List<TextEditingController>.generate(
    3,
    (_) => TextEditingController(text: '+91'),
  );
  final TextEditingController _nameController = TextEditingController();
  int _selectedMinutes = 15;
  bool _saving = false;

  @override
  void dispose() {
    for (final TextEditingController c in _controllers) {
      c.dispose();
    }
    _nameController.dispose();
    super.dispose();
  }

  bool _isIndianNumber(String value) {
    final String v = value.trim();
    final RegExp regex = RegExp(r'^\+91[6-9]\d{9}$');
    return regex.hasMatch(v);
  }

  Future<void> _save() async {
    final List<String> contacts = _controllers.map((e) => e.text.trim()).toList();
    final bool validContacts = contacts.every(_isIndianNumber);
    final String name = _nameController.text.trim();
    if (!validContacts || name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a name and 3 valid +91 phone numbers.')),
      );
      return;
    }
    setState(() => _saving = true);
    await PrefsUtils.setTrustedContacts(contacts);
    await PrefsUtils.setCheckinMinutes(_selectedMinutes);
    await PrefsUtils.setUserName(name);
    await PrefsUtils.setFirstLaunchDone(true);
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/main');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 12),
              const Text('SafeCommute Setup', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Add your profile and trusted contacts.'),
              const SizedBox(height: 20),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Your Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              for (int i = 0; i < _controllers.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _controllers[i],
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Trusted Contact ${i + 1} (+91...)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: _selectedMinutes,
                decoration: const InputDecoration(
                  labelText: 'Check-in timer',
                  border: OutlineInputBorder(),
                ),
                items: const <int>[5, 10, 15, 30]
                    .map((int v) => DropdownMenuItem<int>(value: v, child: Text('$v minutes')))
                    .toList(),
                onChanged: (int? value) {
                  if (value != null) {
                    setState(() => _selectedMinutes = value);
                  }
                },
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(_saving ? 'Saving...' : 'Continue'),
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
