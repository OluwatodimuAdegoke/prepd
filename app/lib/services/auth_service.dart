import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who is signed in, as the app needs it.
class AppUser {
  const AppUser({required this.uid, this.name, this.email});
  final String uid;
  final String? name;
  final String? email;
}

/// A sign-in problem worded for people, shown under the buttons.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sign-in, behind an interface so tests (and runs without Firebase) use
/// [LocalAuthService] and the app uses [FirebaseAuthService].
abstract class AuthService {
  Stream<AppUser?> userChanges();
  Future<void> signInWithApple();
  Future<void> signInWithGoogle();

  /// Emails a one-time sign-in link.
  Future<void> sendEmailLink(String email);

  /// Changes the name shown in greetings and Profile.
  Future<void> updateName(String name);
  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  @override
  Stream<AppUser?> userChanges() => _auth.userChanges().map((u) {
    if (u == null) return null;
    final name = _nameOf(u);
    // Save a name found on the provider (Google, Apple) to the account,
    // so it sticks even when the sign-in itself didn't carry it.
    if ((u.displayName ?? '').trim().isEmpty && name != null) {
      unawaited(u.updateDisplayName(name));
    }
    return AppUser(uid: u.uid, name: name, email: u.email);
  });

  /// The account's name, else the name a sign-in provider holds.
  static String? _nameOf(User u) {
    final own = u.displayName?.trim();
    if (own != null && own.isNotEmpty) return own;
    for (final p in u.providerData) {
      final n = p.displayName?.trim();
      if (n != null && n.isNotEmpty) return n;
    }
    return null;
  }

  @override
  Future<void> updateName(String name) async {
    final user = _auth.currentUser;
    if (user == null || name.trim().isEmpty) return;
    await user.updateDisplayName(name.trim());
    await user.reload();
  }

  Future<void> _withProvider(AuthProvider provider) async {
    try {
      final cred = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      await _fillInName(cred);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  /// Some sign-in flows leave the account's display name empty; take it
  /// from the provider's profile (Google: name, given_name) so greetings
  /// use a real name instead of the email.
  Future<void> _fillInName(UserCredential cred) async {
    final user = cred.user;
    if (user == null || (user.displayName ?? '').trim().isNotEmpty) return;
    final profile = cred.additionalUserInfo?.profile ?? const {};
    final full = (profile['name'] as String?)?.trim();
    final parts = [
      profile['given_name'],
      profile['family_name'],
    ].whereType<String>().where((p) => p.trim().isNotEmpty).join(' ');
    final name = (full != null && full.isNotEmpty) ? full : parts;
    if (name.isEmpty) return;
    await user.updateDisplayName(name);
    await user.reload();
  }

  @override
  Future<void> signInWithApple() => _withProvider(
    AppleAuthProvider()
      ..addScope('email')
      ..addScope('name'),
  );

  @override
  Future<void> signInWithGoogle() =>
      _withProvider(GoogleAuthProvider()..addScope('email'));

  @override
  Future<void> sendEmailLink(String email) async {
    // Needs a link domain and deep links set up first (next step of B1).
    throw const AuthFailure(
      'Email sign-in links are coming soon. Use Apple or Google for now.',
    );
  }

  @override
  Future<void> signOut() => _auth.signOut();

  String _message(FirebaseAuthException e) => switch (e.code) {
    'web-context-canceled' ||
    'canceled' ||
    'popup-closed-by-user' => 'Sign-in was canceled.',
    'operation-not-allowed' =>
      'This sign-in method isn’t turned on yet. Try another one.',
    'account-exists-with-different-credential' =>
      'You already have an account with this email. Sign in the way you did before.',
    'network-request-failed' =>
      'No connection. Check your internet and try again.',
    _ => 'Sign-in didn’t work. Try again.',
  };
}

/// In-memory sign-in for tests and runs without Firebase: every method
/// signs you in straight away.
class LocalAuthService implements AuthService {
  static const _preview = AppUser(
    uid: 'local',
    name: 'Ada Lovelace',
    email: 'ada@school.edu',
  );
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  @override
  Stream<AppUser?> userChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  void _set(AppUser? u) {
    _user = u;
    _controller.add(u);
  }

  @override
  Future<void> signInWithApple() async => _set(_preview);

  @override
  Future<void> signInWithGoogle() async => _set(_preview);

  @override
  Future<void> sendEmailLink(String email) async {}

  @override
  Future<void> updateName(String name) async {
    final u = _user;
    if (u == null || name.trim().isEmpty) return;
    _set(AppUser(uid: u.uid, name: name.trim(), email: u.email));
  }

  @override
  Future<void> signOut() async => _set(null);
}

final authServiceProvider = Provider<AuthService>(
  (ref) => Firebase.apps.isEmpty ? LocalAuthService() : FirebaseAuthService(),
);

/// Full name for display: the account name, else the start of the email.
String displayName(AppUser? u) {
  final name = u?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final email = u?.email;
  if (email != null && email.contains('@')) return email.split('@').first;
  return 'You';
}

/// First name for greetings ("Hey, Ada").
String firstName(AppUser? u) {
  final full = displayName(u);
  return full == 'You' ? 'there' : full.split(' ').first;
}
