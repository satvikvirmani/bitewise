import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Storage service — platform-adaptive.
/// • iOS/Android/macOS: flutter_secure_storage (Keychain / EncryptedSharedPrefs)
/// • Web: SharedPreferences (sessionStorage-backed, acceptable for dev/testing)
///
/// NOTE: Web storage is NOT cryptographically secure. For production web,
/// use HttpOnly cookies served by the backend instead.
class StorageService {
  static const _jwtKey = 'bitewise_jwt';
  static const _accessTokenKey = 'bitewise_access_token';
  static const _refreshTokenKey = 'bitewise_refresh_token';
  static const _userIdKey = 'bitewise_user_id';
  static const _onboardingCompleteKey = 'bitewise_onboarding_complete';
  static const _codeVerifierKey = 'bitewise_code_verifier';

  final FlutterSecureStorage? _secureStorage;
  SharedPreferences? _prefs;

  StorageService()
      : _secureStorage = kIsWeb
            ? null
            : const FlutterSecureStorage(
                aOptions: AndroidOptions(encryptedSharedPreferences: true),
                iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
                mOptions: MacOsOptions(),
              );

  Future<void> _initPrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  // ─── Internal read/write ─────────────────────────────────────

  Future<void> _write(String key, String value) async {
    if (kIsWeb) {
      await _initPrefs();
      await _prefs!.setString(key, value);
    } else {
      await _secureStorage!.write(key: key, value: value);
    }
  }

  Future<String?> _read(String key) async {
    if (kIsWeb) {
      await _initPrefs();
      return _prefs!.getString(key);
    } else {
      return await _secureStorage!.read(key: key);
    }
  }


  // ─── JWT Session Token ────────────────────────────────────────

  Future<void> saveJwt(String jwt) => _write(_jwtKey, jwt);
  Future<String?> getJwt() => _read(_jwtKey);

  // ─── OAuth Tokens ─────────────────────────────────────────────

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await Future.wait([
      _write(_accessTokenKey, accessToken),
      _write(_refreshTokenKey, refreshToken),
    ]);
  }

  Future<String?> getAccessToken() => _read(_accessTokenKey);
  Future<String?> getRefreshToken() => _read(_refreshTokenKey);

  // ─── PKCE Code Verifier ───────────────────────────────────────

  Future<void> saveCodeVerifier(String verifier) => _write(_codeVerifierKey, verifier);
  Future<String?> getCodeVerifier() => _read(_codeVerifierKey);

  // ─── User ID ──────────────────────────────────────────────────

  Future<void> saveUserId(String userId) => _write(_userIdKey, userId);
  Future<String?> getUserId() => _read(_userIdKey);

  // ─── Onboarding ───────────────────────────────────────────────

  Future<void> setOnboardingComplete() => _write(_onboardingCompleteKey, 'true');

  Future<bool> isOnboardingComplete() async {
    final value = await _read(_onboardingCompleteKey);
    return value == 'true';
  }

  // ─── Clear All ────────────────────────────────────────────────

  Future<void> clearAll() async {
    if (kIsWeb) {
      await _initPrefs();
      await Future.wait([
        _prefs!.remove(_jwtKey),
        _prefs!.remove(_accessTokenKey),
        _prefs!.remove(_refreshTokenKey),
        _prefs!.remove(_userIdKey),
        _prefs!.remove(_onboardingCompleteKey),
      ]);
    } else {
      await _secureStorage!.deleteAll();
    }
  }
}
