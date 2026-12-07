import 'dart:async';

import '../../domain/auth/auth_service.dart';
import '../../domain/auth/session.dart';
import '../../domain/auth/user_role.dart';
import 'emulator_client.dart';

/// The local Auth token stays in memory and belongs to one app session.
final class EmulatorAuth implements EmulatorPasswordAuth {
  EmulatorAuth(this._client, {this.onInvalidated});

  final EmulatorClient _client;
  final void Function(String uid)? onInvalidated;
  EmulatorIdentity? _identity;
  Timer? _expires;
  int _attempt = 0;

  @override
  Future<Session> activate(String code) async =>
      throw const ActivationException('El canje de códigos sigue pendiente.');

  @override
  Future<Session> signIn(String email, String password) async {
    _clear();
    final attempt = _attempt;
    if (!email.trim().toLowerCase().endsWith('@example.test')) {
      throw const ActivationException('Usa una cuenta ficticia del emulador.');
    }
    final data = await _client.signIn(email.trim(), password);
    final uid = data['localId'] as String?;
    final token = data['idToken'] as String?;
    final seconds = int.tryParse(data['expiresIn'].toString());
    if (uid == null ||
        uid.isEmpty ||
        token == null ||
        token.isEmpty ||
        seconds == null ||
        seconds <= 0 ||
        _attempt != attempt) {
      throw const ActivationException(
        'La sesión de prueba no está disponible.',
      );
    }
    final profile = await _client.document('profiles', uid, token);
    final role = _role(profile);
    if (_attempt != attempt || role == null || !profile.flag('active')) {
      throw const ActivationException(
        'La cuenta de prueba no está autorizada.',
      );
    }
    final session = Session(
      userId: uid,
      role: role,
      displayName: profile.string('displayName'),
    );
    _identity = EmulatorIdentity._(session, token);
    _expires = Timer(Duration(seconds: seconds), _clear);
    return session;
  }

  EmulatorIdentity? identityFor(String uid, UserRole role) {
    final identity = _identity;
    return identity?.session.userId == uid && identity?.session.role == role
        ? identity
        : null;
  }

  bool isCurrent(EmulatorIdentity identity) => identical(identity, _identity);

  /// Firestore checks the profile on each request. A disabled profile or
  /// a role change ends the local session.
  Future<bool> validate(EmulatorIdentity identity) async {
    if (!isCurrent(identity)) return false;
    try {
      final profile = await _client.document(
        'profiles',
        identity.session.userId,
        identity.token,
      );
      if (!profile.flag('active') || _role(profile) != identity.session.role) {
        if (isCurrent(identity)) _clear();
        return false;
      }
      return isCurrent(identity);
    } on EmulatorRequestException catch (error) {
      if (!error.accessDenied && error.statusCode != 404) rethrow;
      if (isCurrent(identity)) _clear();
      return false;
    }
  }

  static UserRole? _role(EmulatorDocument profile) =>
      switch (profile.string('role')) {
        'pcs' => UserRole.pcs,
        'cuidador' => UserRole.cuidador,
        _ => null,
      };

  void _clear() {
    final previous = _identity;
    _attempt++;
    _expires?.cancel();
    _expires = null;
    _identity = null;
    if (previous != null) onInvalidated?.call(previous.session.userId);
  }

  @override
  Future<void> signOut() async => _clear();

  void dispose() {
    _attempt++;
    _expires?.cancel();
    _identity = null;
  }
}

final class EmulatorIdentity {
  const EmulatorIdentity._(this.session, this.token);

  final Session session;
  final String token;
}
