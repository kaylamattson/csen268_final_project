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

  String? fcmToken;
  NotificationSettings? settings;

  final FirebaseMessaging messaging = FirebaseMessaging.instance;

  StreamSubscription<String>? tokenRefreshSubscription;
  StreamSubscription<RemoteMessage>? messageSubscription;
  StreamSubscription<RemoteMessage>? messageOpenedAppSubscription;
  StreamSubscription<User?>? authSubscription;

  Future<void> syncTokenToFirestore([String? tokenOverride]) async {
    final token = tokenOverride ?? fcmToken;
    final user = FirebaseAuth.instance.currentUser;
    if (token == null || token.isEmpty || user == null) return;

    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
      final snap = await ref.get();
      if (snap.data()?['reminderEnabled'] == false) {
        debugPrint('Notifications are turned off; not saving FCM token');
        return;
      }

      await ref.set({
        'fcmToken': token,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        'utcOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      }, SetOptions(merge: true));
      debugPrint('Saved FCM token to Firestore');
    } catch (error) {
      debugPrint('Could not save FCM token: $error');
    }
  }

  Future<bool> enableNotifications() async {
    settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    final allowed = settings?.authorizationStatus == AuthorizationStatus.authorized ||
        settings?.authorizationStatus == AuthorizationStatus.provisional;
    if (!allowed) {
      return false;
    }

    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final apnsToken = await messaging.getAPNSToken();
      debugPrint('iOS APNs token: $apnsToken');
    }

    final token = await messaging.getToken();
    fcmToken = token;
    await syncTokenToFirestore(token);
    return true;
  }

  Future<void> init() async {
    final supported = await messaging.isSupported();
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

    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final apnsToken = await messaging.getAPNSToken();
      debugPrint('iOS APNs token at init: $apnsToken');
    }

    tokenRefreshSubscription = messaging.onTokenRefresh.listen(
      (String newToken) {
        fcmToken = newToken;
        debugPrint('Refreshed FCM token: $newToken');
        syncTokenToFirestore(newToken);
      },
      onError: (err) {
        debugPrint('Error listening to FCM token refresh: $err');
      },
    );

    try {
      final initialToken = await messaging.getToken();
      fcmToken = initialToken;
      debugPrint('Initial FCM token: $initialToken');
      await syncTokenToFirestore(initialToken);
    } on FirebaseException catch (e) {
      debugPrint('Firebase Messaging token fetch failed (${e.code}): ${e.message}');
    } catch (e) {
      debugPrint('Unexpected error fetching FCM token: $e');
    }

    authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        syncTokenToFirestore();
      }
    });

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    messageOpenedAppSubscription =
        FirebaseMessaging.onMessageOpenedApp.listen((message) {
      add(NotificationsOnMessageOpenedAppEvent(message: message));
    });

    messageSubscription = FirebaseMessaging.onMessage.listen((message) {
      add(NotificationsOnMessageEvent(message: message));
    });

    final RemoteMessage? initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      add(NotificationsOnBackgroundMessageEvent(message: initialMessage));
    }
  }

  @override
  Future<void> close() {
    tokenRefreshSubscription?.cancel();
    messageSubscription?.cancel();
    messageOpenedAppSubscription?.cancel();
    authSubscription?.cancel();
    return super.close();
  }
}