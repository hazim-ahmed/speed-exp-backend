class AppConfig {
  const AppConfig._();

  /// Base URL for the backend REST API.
  /// Override at build/run time with:
  /// `--dart-define=API_BASE_URL=https://api.example.com/api/v1`
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://speed-exp-api.vercel.app/api/v1',
  );

  static const String tokenStorageKey = 'speed_exp_jwt_token';
  static const String appTitle = 'بنيان المالي';
  static const String companyName = 'شركة أبراج الرفاهية';
  static const String defaultCurrency = 'ر.س';
}
