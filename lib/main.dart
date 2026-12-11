import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'theme/app_colors.dart';
import 'screens/splash_screen.dart';
import 'firebase_options.dart';
import 'cubits/notifications/notifications_bloc.dart';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  runApp(const SensleApp());
}

class SensleApp extends StatelessWidget {
  const SensleApp({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => NotificationsBloc()..init(),
        child: MaterialApp(
          title: 'Sensle',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: scaffoldMessengerKey,
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: Colors.white,
            colorScheme: ColorScheme.fromSeed(seedColor: C.teal),
            textTheme: const TextTheme(
              bodyMedium: TextStyle(color: C.ink, fontSize: 16),
            ),
          ),
          builder: (context, child) {
            return BlocListener<NotificationsBloc, NotificationsState>(
              listener: (context, state) {
                if (state is NotificationsReceivedState) {
                  final n = state.message.notification;
                  if (n != null) {
                    scaffoldMessengerKey.currentState?.showSnackBar(
                      SnackBar(content: Text('${n.title}: ${n.body}')),
                    );
                  }
                }
              },
              child: child!,
            );
          },
          home: const SplashScreen(),
        ),
      );
}