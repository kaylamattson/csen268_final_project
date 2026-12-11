import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubits/notifications/notifications_bloc.dart';
import 'login_screen.dart';

import '../cubits/notifications/notifications_bloc.dart';
import '../theme/app_colors.dart';
import '../widgets/app_text.dart';
import '../widgets/pill_button.dart';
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
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: C.ink),
        title: heading('Profile', size: 24, color: C.ink),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const SizedBox(height: 16),
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: C.pale,
                shape: BoxShape.circle,
                border: Border.all(
                  color: C.teal.withValues(alpha: 0.45),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.person_outline_rounded,
                size: 50,
                color: C.ink,
              ),
            ),
            const SizedBox(height: 18),
            heading('My Account', size: 28, color: Colors.black),
            const SizedBox(height: 6),
            labelText(
              user?.email ?? 'No email available',
              align: TextAlign.center,
              size: 15,
              color: const Color(0xFF68767A),
            ),
            const SizedBox(height: 35),

            // Notification settings
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: C.pale,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: C.teal.withValues(alpha: 0.35)),
              ),
              child: _loadingReminder
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator(color: C.teal),
                      ),
                    )
                  : Column(
                      children: [
                        SwitchListTile(
                          activeThumbColor: Colors.white,
                          activeTrackColor: C.teal,
                          title: heading('Notifications', size: 17, color: C.ink),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: labelText(
                              'Daily reminder, skipped on days you have already finished the challenge.',
                              size: 13,
                              color: const Color(0xFF3E5256),
                            ),
                          ),
                          value: _reminderEnabled,
                          onChanged: _toggleReminders,
                        ),
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: C.teal.withValues(alpha: 0.2),
                        ),
                        ListTile(
                          enabled: _reminderEnabled,
                          leading: Icon(
                            Icons.access_time_rounded,
                            color: _reminderEnabled ? C.ink : Colors.black38,
                          ),
                          title: labelText(
                            'Reminder time',
                            size: 15,
                            color: _reminderEnabled ? Colors.black : Colors.black38,
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _reminderTime.format(context),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: _reminderEnabled ? C.ink : Colors.black38,
                              ),
                            ),
                          ),
                          onTap: _reminderEnabled ? _pickReminderTime : null,
                        ),
                      ],
                    ),
            ),

            const SizedBox(height: 28),
            Pill(
              text: isLoggingOut ? 'Logging Out...' : 'Log Out',
              color: const Color(0xFFF7DFE5),
              textColor: const Color(0xFF753C53),
              width: double.infinity,
              onTap: isLoggingOut ? () {} : logOut,
            ),
          ],
        ),
      ),
    );
  }
}