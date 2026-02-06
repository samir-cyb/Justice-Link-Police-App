import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/main_screen.dart';
import 'screens/emergency_alert_screen.dart';
import 'services/auth_service.dart';
import 'services/emergency_alert_service.dart';
import 'models/emergency_model.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase
  try {
    await Supabase.initialize(
      url: 'https://nlzepbocfljoreltzzup.supabase.co',
      anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5semVwYm9jZmxqb3JlbHR6enVwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTA2OTc3NzAsImV4cCI6MjA2NjI3Mzc3MH0.WdUlvCpG4D2L3CANvdNAENlOm1K0feKIi-zT5vNFyZw',
    );
    developer.log('Supabase initialized successfully');
  } catch (e) {
    developer.log('Error initializing Supabase: $e');
  }

  // Initialize emergency alert service
  try {
    await EmergencyAlertService().initialize();
    developer.log('Emergency Alert Service initialized');
  } catch (e) {
    developer.log('Error initializing Emergency Alert Service: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  EmergencyModel? _pendingEmergency;
  final _alertService = EmergencyAlertService();

  @override
  void initState() {
    super.initState();
    _setupEmergencyListener();
    _checkForActiveEmergency();
  }

  void _setupEmergencyListener() {
    // Listen for new emergencies detected by the service
    _alertService.onEmergencyDetected = (emergency) {
      developer.log('🚨 Main app received emergency: ${emergency.id}');

      // Only show alert if not already showing
      if (_pendingEmergency?.id != emergency.id) {
        setState(() {
          _pendingEmergency = emergency;
        });
      }
    };

    // Listen for resolved emergencies
    _alertService.onEmergencyResolved = (emergencyId) {
      if (_pendingEmergency?.id == emergencyId) {
        setState(() {
          _pendingEmergency = null;
        });
      }
    };
  }

  Future<void> _checkForActiveEmergency() async {
    // Check if there's already an active emergency from storage
    // This handles app restarts while emergency is active
  }

  void _clearEmergency() {
    setState(() {
      _pendingEmergency = null;
    });
  }

  @override
  void dispose() {
    _alertService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
      ],
      child: MaterialApp(
        title: 'Justice Link Police',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6C63FF),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        // If there's a pending emergency, show alert screen first
        home: _pendingEmergency != null
            ? EmergencyAlertScreen(
          emergency: _pendingEmergency!,
          onDismiss: _clearEmergency, // This now works!
        )
            : const AuthWrapper(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/signup': (context) => const SignupScreen(),
          '/main': (context) => const MainScreen(),
        },
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);

    if (authService.currentUser != null) {
      return const MainScreen();
    }
    return const LoginScreen();
  }
}