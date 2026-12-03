import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../firebase_options.dart';

part 'notifications_event.dart';
part 'notifications_state.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('Handling a background message: ${message.messageId}');
  debugPrint('Message data: ${message.data}');
  debugPrint('Message notification: ${message.notification?.title}');
  debugPrint('Message notification: ${message.notification?.body}');
}

enum NotificationType { onMessage, onBackgroundMessage, onMessageOpenedApp }

class NotificationsBloc extends Bloc<NotificationsEvent, NotificationsState> {
  NotificationsBloc() : super(NotificationsInitial()) {
    on<NotificationsOnMessageEvent>((event, emit) {
      emit(
        NotificationsReceivedState(
          message: event.message,
          notificationType: NotificationType.onMessage,
        ),
      );
    });
    on<NotificationsOnMessageOpenedAppEvent>((event, emit) {
      emit(
        NotificationsReceivedState(
          message: event.message,
          notificationType: NotificationType.onMessageOpenedApp,
        ),
      );
    });
    on<NotificationsOnBackgroundMessageEvent>((event, emit) {
      emit(
        NotificationsReceivedState(
          message: event.message,
          notificationType: NotificationType.onBackgroundMessage,
        ),
      );
    });
  }

  String? firebaseInstallationID;
  NotificationSettings? settings;

  FirebaseMessaging messaging = FirebaseMessaging.instance;

  StreamSubscription<String>? registeredSubscription;
  StreamSubscription<RemoteMessage>? messageSubscription;
  StreamSubscription<RemoteMessage>? messageOpenedAppSubscription;
  StreamSubscription<User?>? authSubscription;

  // Stores the ID on the signed-in user's document. The Cloud Function reads
  // the "fcmToken" field to decide who gets the daily reminder.
  Future<void> onInstallationID() async {
    final id = firebaseInstallationID;
    final user = FirebaseAuth.instance.currentUser;
    if (id == null || user == null) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'fcmToken': id,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      debugPrint('Saved installation ID to Firestore');
    } catch (error) {
      debugPrint('Could not save installation ID: $error');
    }
  }

  void init() async {
    bool supported = await messaging.isSupported();
    debugPrint('Messaging Supported: $supported');

    settings = await messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    debugPrint('Notification permission: ${settings?.authorizationStatus}');

    registeredSubscription = messaging.onRegistered.listen(
      (String installationId) {
        firebaseInstallationID = installationId;
        debugPrint('Firebase Installation ID: $installationId');
        onInstallationID();
      },
      onError: (err) {
        debugPrint('Error getting Firebase Installation ID: $err');
      },
    );
    await messaging.register();

    // The user may sign in after the app starts, so save again on sign-in.
    authSubscription = FirebaseAuth.instance.authStateChanges().listen((_) {
      onInstallationID();
    });

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    messageOpenedAppSubscription =
        FirebaseMessaging.onMessageOpenedApp.listen((message) {});

    messageSubscription = FirebaseMessaging.onMessage.listen((message) {
      add(NotificationsOnMessageEvent(message: message));
    });

    RemoteMessage? message =
        await FirebaseMessaging.instance.getInitialMessage();
    if (message != null) {
      add(NotificationsOnBackgroundMessageEvent(message: message));
    }
  }

  @override
  Future<void> close() {
    registeredSubscription?.cancel();
    messageSubscription?.cancel();
    messageOpenedAppSubscription?.cancel();
    authSubscription?.cancel();
    return super.close();
  }
}