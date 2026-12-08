/// Build-time endpoints only. Never put passwords, SMS codes or keys here.
class ApiConfiguration {
  const ApiConfiguration({
    required this.baseUrl,
    required this.isRelease,
    this.allowProduction = false,
  });

  final String baseUrl;
  final bool isRelease;
  final bool allowProduction;

  static const productionHost = 'fresh.ssszhuo.com';
  static const releaseHosts = {'rider-test.ssszhuo.com', productionHost};

  bool get isValid {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return false;
    }
    if (uri.host == productionHost && !allowProduction) return false;
    if (isRelease &&
        (uri.scheme != 'https' ||
            !releaseHosts.contains(uri.host) ||
            uri.port != 443)) {
      return false;
    }
    // Avoid double slashes when API paths are appended.
    return !baseUrl.endsWith('/');
  }
}

class LegalConfiguration {
  const LegalConfiguration({
    required this.privacyUrl,
    required this.termsUrl,
    required this.version,
    this.testDraft = false,
  });

  const LegalConfiguration.fromEnvironment()
    : privacyUrl = const String.fromEnvironment('PRIVACY_POLICY_URL'),
      termsUrl = const String.fromEnvironment('USER_TERMS_URL'),
      version = const String.fromEnvironment('LEGAL_DOCUMENT_VERSION'),
      testDraft = const bool.fromEnvironment('TEST_LEGAL_DRAFT');

  final String privacyUrl;
  final String termsUrl;
  final String version;
  final bool testDraft;

  static bool validUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        uri.host != 'localhost' &&
        !uri.host.endsWith('.local') &&
        !RegExp(r'^[\d.]+$').hasMatch(uri.host) &&
        uri.userInfo.isEmpty &&
        uri.port == 443;
  }

  bool get isConfigured =>
      validUrl(privacyUrl) &&
      validUrl(termsUrl) &&
      (version.trim().isNotEmpty || testDraft);

  // Changing either document address or version requires renewed agreement.
  String get consentIdentity => '$version\n$privacyUrl\n$termsUrl';
}
