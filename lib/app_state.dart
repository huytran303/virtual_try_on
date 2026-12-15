import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';

/// Session plus the in-progress try-on (chosen garment and photo). Lives for the app session only;
/// just the login token is persisted, in the platform secure storage.
class AppState extends ChangeNotifier {
  AppState({Api? api, FlutterSecureStorage? storage})
    : api = api ?? Api(),
      _storage = storage ?? const FlutterSecureStorage() {
    this.api.onUnauthenticated = _sessionExpired;
    newAttempt();
  }

  final Api api;
  final FlutterSecureStorage _storage;

  String? email;
  bool sessionExpired = false;

  /// The photo guide and processing notice were accepted on this device.
  bool guideAccepted = false;
  Garment? garment;

  /// The user's own photo of a garment (e.g. saved from a shop page); set instead of [garment].
  Uint8List? garmentPhoto;
  Uint8List? bottomPhoto;
  TryScope scope = TryScope.top;
  bool get needsFullBody => scope != TryScope.top;
  Uint8List? photo;

  /// Idempotency key for the current photo + garment pair. It is reused when the same submit is resent
  /// (double tap, timeout) and replaced when either input changes or the attempt fails.
  late String attemptKey;
  String? _attemptJobId;

  /// Photos behind the jobs created in this session, so the result screen can show "before".
  final Map<String, Uint8List> originals = {};

  bool get loggedIn => api.token != null;

  Future<void> restore() async {
    try {
      api.token = await _storage.read(key: 'token');
      email = await _storage.read(key: 'email');
      guideAccepted = await _storage.read(key: 'guideAccepted') == 'true';
    } catch (_) {
      api.token = null; // unreadable keystore: start signed out
    }
    notifyListeners();
  }

  Future<void> signIn(AuthResult result) async {
    api.token = result.token;
    email = result.email;
    sessionExpired = false;
    notifyListeners();
    await _storage.write(key: 'token', value: result.token);
    await _storage.write(key: 'email', value: result.email);
  }

  Future<void> acceptGuide() async {
    guideAccepted = true;
    notifyListeners();
    try {
      await _storage.write(key: 'guideAccepted', value: 'true');
    } catch (_) {
      // Unwritable keystore: the guide is simply shown again next launch.
    }
  }

  /// Explicit sign-out also forgets the photo; an expired session keeps it so the user can carry on.
  Future<void> signOut() async {
    try {
      await api.logout();
    } on ApiException {
      // Best effort: the local session is cleared either way.
    }
    await forgetAccount();
  }

  /// Local part of signing out, also used after the account was deleted on the server.
  Future<void> forgetAccount() async {
    api.token = null;
    photo = null;
    garmentPhoto = null;
    bottomPhoto = null;
    scope = TryScope.top;
    originals.clear();
    newAttempt();
    await _clearStored();
  }

  void _sessionExpired() {
    sessionExpired = true;
    _clearStored();
  }

  Future<void> _clearStored() async {
    email = null;
    notifyListeners();
    await _storage.delete(key: 'token');
    await _storage.delete(key: 'email');
  }

  void selectGarment(Garment value) {
    garment = value;
    garmentPhoto = null;
    bottomPhoto = null;
    scope = value.isOutfit ? TryScope.outfit : TryScope.top;
    newAttempt();
    notifyListeners();
  }

  void setGarmentPhoto(
    Uint8List value, {
    TryScope scope = TryScope.top,
    Uint8List? bottom,
  }) {
    assert((scope == TryScope.separates) == (bottom != null));
    this.scope = scope;
    bottomPhoto = bottom;
    garmentPhoto = value;
    garment = null;
    newAttempt();
    notifyListeners();
  }

  void setPhoto(Uint8List value) {
    photo = value;
    newAttempt();
    notifyListeners();
  }

  void newAttempt() {
    final random = Random.secure();
    attemptKey = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _attemptJobId = null;
  }

  void jobCreated(TryOnJob job) {
    _attemptJobId = job.id;
    originals[job.id] = photo!;
  }

  /// A failed job must not block a manual retry with the same inputs.
  void jobFailed(String jobId) {
    if (_attemptJobId == jobId) newAttempt();
  }
}

late AppState app;
