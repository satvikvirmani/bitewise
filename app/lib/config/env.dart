import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment configuration loaded from .env file via flutter_dotenv.
class Env {
  static String get apiBaseUrl =>
      dotenv.env['API_BASE_URL'] ?? 'http://localhost:8080/api/v1';

  static String get swiggyClientId =>
      dotenv.env['SWIGGY_CLIENT_ID'] ?? '';

  static String get swiggyOauthUrl =>
      dotenv.env['SWIGGY_OAUTH_URL'] ?? 'https://oauth.swiggy.com';

  static String get swiggyRedirectUri =>
      dotenv.env['SWIGGY_REDIRECT_URI'] ?? 'http://localhost:3000/auth/callback';
}
