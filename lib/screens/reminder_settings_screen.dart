import 'package:flutter/material.dart';

import '../main.dart' show reminderService;

class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key});

  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen> {
  bool _enabled = false;
  TimeOfDay _time = const TimeOfDay(hour: 19, minute: 0);
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await reminderService.getSettings();
    if (!mounted) return;
    setState(() {
      _enabled = settings.enabled;
      _time = settings.time;
      _loading = false;
    });
  }

  Future<void> _toggle(bool value) async {
    if (value) {
      final granted = await reminderService.enable(_time);
      if (!mounted) return;
      if (!granted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notification permission was denied. '
                'You can enable it in your device settings.'),
          ),
        );
        return;
      }
    } else {
      await reminderService.disable();
      if (!mounted) return;
    }
    setState(() => _enabled = value);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked == null) return;

    setState(() => _time = picked);
    if (_enabled) {
      await reminderService.enable(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daily reminder')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                SwitchListTile(
                  title: const Text('Remind me every day'),
                  subtitle: const Text('Get a nudge to do your Daily Challenge'),
                  value: _enabled,
                  onChanged: _toggle,
                ),
                ListTile(
                  title: const Text('Reminder time'),
                  subtitle: Text(_time.format(context)),
                  trailing: const Icon(Icons.access_time),
                  onTap: _pickTime,
                ),
              ],
            ),
    );
  }
}