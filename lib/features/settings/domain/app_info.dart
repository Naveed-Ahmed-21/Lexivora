/// Centralized product metadata matching `pubspec.yaml` and repository docs.
abstract final class AppInfo {
  static const String appName = 'Articulation';
  static const String tagline = 'English Vocabulary & Speaking Practice';
  static const String version = '1.0.0';
  static const String buildNumber = '1';
  static const String versionLabel = '$version (Build $buildNumber)';
  static const int dailyWordGoal = 10;
  static const String packageName = 'com.naveed.lexivora';
  static const String repositoryUrl =
      'https://github.com/Naveed-Ahmed-21/Lexivora';
  static const String legalEffectiveDate = 'January 1, 2027';
  static const String termsVersion = '2027-01-01.1';

  /// Verified publisher/contact details supplied for Lexivora.
  static const String publisherName = 'Naveed Ahmed K';
  static const String supportEmail = 'naveedahmedk06@gmail.com';
  static const String contactPlaceholder = publisherName;
  static const String contactEmailPlaceholder = supportEmail;
}
