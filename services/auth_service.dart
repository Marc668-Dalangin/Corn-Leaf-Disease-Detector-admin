import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/admin_models.dart';
import 'admin_data_service.dart';

class AdminAuthService {
  AdminAuthService._();
  static final instance = AdminAuthService._();

  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  late final Stream<User?> _authStateChanges = _auth.authStateChanges();
  String? _pendingSignOutMessage;

  Stream<User?> get authStateChanges => _authStateChanges;
  User? get currentUser => _auth.currentUser;
  String? get pendingSignOutMessage => _pendingSignOutMessage;

  Future<void> configureSessionPersistence() async {
    if (kIsWeb) await _auth.setPersistence(Persistence.SESSION);
  }

  Future<void> seedDefaultAdmin() async {
    const email = 'admin@gmail.com';
    const password = 'admin123';
    UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') rethrow;
      credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    }

    final user = credential.user!;
    final adminRef = _firestore.collection('admin_users').doc(user.uid);
    final existing = await adminRef.get();
    final data = existing.data();
    if (!existing.exists ||
        data?['username'] != 'admin' ||
        data?['email'] != email ||
        data?['role'] != 'admin' ||
        data?['createdAt'] == null) {
      await adminRef.set({
        'username': 'admin',
        'email': email,
        'role': 'admin',
        'createdAt': data?['createdAt'] ?? FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<AdminProfile> signIn(String email, String password) async {
    _pendingSignOutMessage = null;
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      throw const FormatException('Enter both email and password.');
    }

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      return await _requireAdmin(credential.user!);
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  Future<AdminProfile> _requireAdmin(User user) async {
    final doc = await _firestore.collection('admin_users').doc(user.uid).get();
    if (!doc.exists || doc.data()?['role'] != 'admin') {
      await signOut();
      throw const AuthException(
        'This account is not authorized for the admin panel.',
      );
    }
    return AdminProfile.fromDoc(doc);
  }

  Future<void> updateCredentials({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedEmail)) {
      throw const FormatException('Enter a valid email address.');
    }
    if (password.length < 8) {
      throw const FormatException('Password must be at least 8 characters.');
    }
    final user = _auth.currentUser;
    if (user == null) throw const AuthException('Your session has expired.');
    final profile = await _requireAdmin(user);
    if (user.email != normalizedEmail) {
      await user.verifyBeforeUpdateEmail(normalizedEmail);
    }
    await user.updatePassword(password);
    await _firestore.collection('admin_users').doc(profile.uid).update({
      'email': normalizedEmail,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut({String? loginMessage}) async {
    _pendingSignOutMessage = loginMessage;
    AdminDataService.instance.clearSessionCache();
    await _auth.signOut();
  }

  String _messageFor(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-credential':
      case 'wrong-password':
        return 'Invalid username or password.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      default:
        return error.message ?? 'Unable to sign in.';
    }
  }
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}
