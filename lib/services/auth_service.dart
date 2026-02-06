// services/auth_service.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';

class AuthService with ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  UserModel? _currentUser;

  UserModel? get currentUser => _currentUser;

  Future<void> signUpWithEmailAndPassword(
      String email,
      String password,
      String fullName,
      String badgeNumber,
      String station,
      String phoneNumber,
      ) async {
    try {
      // 1. Create auth user
      final AuthResponse authResponse = await _supabase.auth.signUp(
        email: email,
        password: password,
      );

      final user = authResponse.user;
      if (user == null) throw Exception('Failed to create user');

      // 2. Create police profile with station
      await _supabase.from('police_users').insert({
        'uid': user.id,
        'email': email,
        'full_name': fullName,
        'badge_number': badgeNumber,
        'station': station,
        'phone_number': phoneNumber,
        'role': 'police',
        'created_at': DateTime.now().toIso8601String(),
      });

      _currentUser = UserModel(
        uid: user.id,
        email: email,
        fullName: fullName,
        occupation: 'Police Officer',
        area: station,
      );
      notifyListeners();
    } on PostgrestException catch (e) {
      throw Exception('Database error: ${e.message}');
    } on AuthException catch (e) {
      throw Exception('Auth error: ${e.message}');
    } catch (e) {
      throw Exception('Sign up failed: $e');
    }
  }

  Future<void> signInWithEmailAndPassword(String email, String password) async {
    try {
      final AuthResponse response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user == null) throw Exception('Failed to sign in');

      // Load police profile
      final profile = await _supabase
          .from('police_users')
          .select('*')
          .eq('uid', user.id)
          .single();

      _currentUser = UserModel(
        uid: user.id,
        email: email,
        fullName: profile['full_name'],
        occupation: 'Police Officer',
        area: profile['station'],
      );
      notifyListeners();
    } on AuthException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Sign in failed: $e');
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _supabase.auth.resetPasswordForEmail(email);
    } on AuthException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Failed to send reset email: $e');
    }
  }

  Future<void> signOut() async {
    await _supabase.auth.signOut();
    _currentUser = null;
    notifyListeners();
  }

  Future<void> checkCurrentUser() async {
    final session = _supabase.auth.currentSession;
    if (session != null) {
      final profile = await _supabase
          .from('police_users')
          .select('*')
          .eq('uid', session.user.id)
          .single();

      _currentUser = UserModel(
        uid: session.user.id,
        email: session.user.email,
        fullName: profile['full_name'],
        occupation: 'Police Officer',
        area: profile['station'],
      );
      notifyListeners();
    }
  }
}