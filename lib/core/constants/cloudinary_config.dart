/// Credentials for the receipt, photo and ID-proof uploads.
///
/// Firebase Cloud Storage requires the Blaze pricing plan, so binary assets go
/// straight to Cloudinary instead, using an *unsigned* upload preset. Unsigned
/// uploads need no API secret, which is what makes them safe to ship inside a
/// client build.
///
/// The values must be provided at build time via --dart-define:
///
/// ```sh
/// flutter run \
///   --dart-define=CLOUDINARY_CLOUD_NAME=your-cloud \
///   --dart-define=CLOUDINARY_UPLOAD_PRESET=your_preset \
///   --dart-define=CLOUDINARY_API_KEY=your_api_key \
///   --dart-define=CLOUDINARY_API_SECRET=your_api_secret
/// ```
///
/// **DO NOT commit actual credentials to version control.**
abstract final class CloudinaryConfig {
  static const String _placeholder = 'YOUR_CLOUD_NAME';
  static const String _uploadPresetPlaceholder = 'YOUR_UPLOAD_PRESET';
  static const String _apiKeyPlaceholder = 'YOUR_API_KEY';
  static const String _apiSecretPlaceholder = 'YOUR_API_SECRET';

  /// Not a secret: the cloud name is visible in every delivery URL.
  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: _placeholder,
  );

  /// Must exist in the Cloudinary console with **Signing Mode: Unsigned**.
  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: _uploadPresetPlaceholder,
  );

  /// API Key for signed operations like permanent asset deletion.
  /// SECURITY: Only used for signed delete operations. Set via --dart-define.
  static const String apiKey = String.fromEnvironment(
    'CLOUDINARY_API_KEY',
    defaultValue: _apiKeyPlaceholder,
  );

  /// API Secret for signed operations like permanent asset deletion.
  /// SECURITY: Never exposed to client code. Only used in Cloud Functions.
  static const String apiSecret = String.fromEnvironment(
    'CLOUDINARY_API_SECRET',
    defaultValue: _apiSecretPlaceholder,
  );

  static bool get isConfigured =>
      cloudName.isNotEmpty &&
      cloudName != _placeholder &&
      uploadPreset.isNotEmpty &&
      uploadPreset != _uploadPresetPlaceholder;

  static bool get hasApiCredentials =>
      isConfigured &&
      apiKey.isNotEmpty &&
      apiKey != _apiKeyPlaceholder &&
      apiSecret.isNotEmpty &&
      apiSecret != _apiSecretPlaceholder;
}
