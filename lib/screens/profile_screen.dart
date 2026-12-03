import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubits/notifications/notifications_bloc.dart';
import 'login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool isLoggingOut = false;

  // Notification settings
  bool _reminderEnabled = true;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 19, minute: 0);
  bool _loadingReminder = true;

  DocumentReference<Map<String, dynamic>>? get _userDoc {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(user.uid);
  }

  @override
  void initState() {
    super.initState();
    _loadReminderSettings();
  }

  Future<void> _loadReminderSettings() async {
    try {
      final snap = await _userDoc?.get();
      final data = snap?.data();
      if (data != null) {
        _reminderEnabled = data['reminderEnabled'] != false;
        _reminderTime = TimeOfDay(
          hour: (data['reminderHour'] as num?)?.toInt() ?? 19,
          minute: (data['reminderMinute'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (error) {
      debugPrint('Could not load reminder settings: $error');
    }
    if (!mounted) return;
    setState(() => _loadingReminder = false);
  }

  Future<void> _saveReminderSettings() async {
    try {
      await _userDoc?.set({
        'reminderEnabled': _reminderEnabled,
        'reminderHour': _reminderTime.hour,
        'reminderMinute': _reminderTime.minute,
        'utcOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      }, SetOptions(merge: true));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save reminder settings: $error')),
      );
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
    );
    if (picked == null) return;
    setState(() => _reminderTime = picked);
    await _saveReminderSettings();
  }

  Future<void> _toggleReminders(bool value) async {
    final bloc = context.read<NotificationsBloc>();
    setState(() => _reminderEnabled = value);
    await _saveReminderSettings();

    if (value) {
      final granted = await bloc.enableNotifications();
      if (!granted) {
        if (!mounted) return;
        setState(() => _reminderEnabled = false);
        await _saveReminderSettings();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notifications are blocked. Enable them in your '
                'device settings, then try again.'),
          ),
        );
      }
    } else {
      // Remove the token so nothing can be sent to this device.
      try {
        await _userDoc?.update({'fcmToken': FieldValue.delete()});
      } catch (error) {
        debugPrint('Could not remove FCM token: $error');
      }
    }
  }

  Future<void> logOut() async {
    if (isLoggingOut) return;

    setState(() {
      isLoggingOut = true;
    });

    try {
      // Stop sending reminders to this device for this account.
      try {
        await _userDoc?.update({'fcmToken': FieldValue.delete()});
      } catch (error) {
        debugPrint('Could not remove FCM token: $error');
      }

      await FirebaseAuth.instance.signOut();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoggingOut = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not log out: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBF7),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFBF7),
        title: const Text(
          'Profile',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 26,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const SizedBox(height: 45),
            const CircleAvatar(
              radius: 48,
              backgroundColor: Color(0xFFE5D7F0),
              child: Icon(
                Icons.person_outline,
                size: 55,
                color: Color(0xFF765A91),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'My Account',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 27,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              user?.email ?? 'No email available',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                color: Color(0xFF68767A),
              ),
            ),
            const SizedBox(height: 35),

            // Notification settings
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF3ECF8),
                borderRadius: BorderRadius.circular(18),
              ),
              child: _loadingReminder
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Column(
                      children: [
                        SwitchListTile(
                          title: const Text(
                            'Notifications',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: const Text(
                            'Daily reminder, skipped on days you have already finished the challenge',
                          ),
                          value: _reminderEnabled,
                          onChanged: _toggleReminders,
                        ),
                        ListTile(
                          enabled: _reminderEnabled,
                          title: const Text('Reminder time'),
                          subtitle: Text(_reminderTime.format(context)),
                          trailing: const Icon(Icons.access_time),
                          onTap: _reminderEnabled ? _pickReminderTime : null,
                        ),
                      ],
                    ),
            ),

            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: isLoggingOut ? null : logOut,
                icon: const Icon(Icons.logout),
                label: Text(
                  isLoggingOut ? 'Logging Out...' : 'Log Out',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF7DFE5),
                  foregroundColor: const Color(0xFF753C53),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}