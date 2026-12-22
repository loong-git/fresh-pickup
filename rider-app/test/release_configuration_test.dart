import 'package:flutter_test/flutter_test.dart';
import 'package:kuaintu_rider/release_configuration.dart';

void main() {
  test(
    'Release accepts only approved HTTPS hosts without embedded credentials',
    () {
      for (final url in [
        '',
        'http://rider-test.ssszhuo.com',
        'http://127.0.0.1:3002',
        'https://192.168.110.127',
        'https://localhost',
        'https://unknown.example',
        'https://rider-test.ssszhuo.com:3003',
        'https://user:secret@rider-test.ssszhuo.com',
        'https://rider-test.ssszhuo.com?token=test',
        'https://rider-test.ssszhuo.com#fragment',
        'https://rider-test.ssszhuo.com/api',
        'https://fresh.ssszhuo.com',
      ]) {
        expect(
          ApiConfiguration(baseUrl: url, isRelease: true).isValid,
          isFalse,
          reason: url,
        );
      }
      expect(
        const ApiConfiguration(
          baseUrl: 'https://rider-test.ssszhuo.com',
          isRelease: true,
        ).isValid,
        isTrue,
      );
      expect(
        const ApiConfiguration(
          baseUrl: 'https://fresh.ssszhuo.com',
          isRelease: true,
          allowProduction: true,
        ).isValid,
        isTrue,
      );
    },
  );

  test('Debug retains local HTTP without enabling production implicitly', () {
    expect(
      const ApiConfiguration(
        baseUrl: 'http://127.0.0.1:3002',
        isRelease: false,
      ).isValid,
      isTrue,
    );
    expect(
      const ApiConfiguration(
        baseUrl: 'http://192.168.110.127:3003',
        isRelease: false,
      ).isValid,
      isTrue,
    );
    expect(
      const ApiConfiguration(
        baseUrl: 'file:///tmp/api',
        isRelease: false,
      ).isValid,
      isFalse,
    );
    expect(
      const ApiConfiguration(
        baseUrl: 'https://fresh.ssszhuo.com',
        isRelease: false,
      ).isValid,
      isFalse,
    );
  });

  test('Legal documents require two HTTPS URLs and a version', () {
    expect(
      const LegalConfiguration(
        privacyUrl: '',
        termsUrl: '',
        version: '',
      ).isConfigured,
      isFalse,
    );
    expect(
      const LegalConfiguration(
        privacyUrl: 'http://legal.example/privacy',
        termsUrl: 'https://legal.example/terms',
        version: 'v1',
      ).isConfigured,
      isFalse,
    );
    const first = LegalConfiguration(
      privacyUrl: 'https://legal.example/privacy',
      termsUrl: 'https://legal.example/terms',
      version: 'v1',
    );
    const changed = LegalConfiguration(
      privacyUrl: 'https://legal.example/privacy',
      termsUrl: 'https://legal.example/terms',
      version: 'v2',
    );
    expect(first.isConfigured, isTrue);
    expect(first.consentIdentity, isNot(changed.consentIdentity));
  });

  test('Test draft links can gate internal TestFlight without a formal version', () {
    const configuration = LegalConfiguration(
      privacyUrl: 'https://rider-test.ssszhuo.com/legal/privacy.html',
      termsUrl: 'https://rider-test.ssszhuo.com/legal/terms.html',
      version: '',
      testDraft: true,
    );
    expect(configuration.isConfigured, isTrue);
  });
}
