class AppConfig {
  const AppConfig._();

  /// Base URL for the backend REST API.
  /// Override at build/run time with:
  /// `--dart-define=API_BASE_URL=https://api.example.com/api/v1`
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://speed-exp-backend.onrender.com/api/v1',
  );

  static const String tokenStorageKey = 'speed_exp_jwt_token';
  static const String appTitle = 'نظام حسابات المقاولات والعهدة النقدية';
  static const String defaultCurrency = 'ر.س';
}
