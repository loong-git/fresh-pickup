import base64
import unittest

from validate_ios_release import validate


def env(defines=None, **settings):
    values = {
        'CONFIGURATION': 'Release',
        'DEVELOPMENT_TEAM': 'TEST_TEAM_ONLY',
        'DART_DEFINES': ','.join(base64.b64encode((k+'='+v).encode()).decode()
                               for k, v in (defines or {}).items()),
    }
    return {**values, **settings}


class ReleaseGateTest(unittest.TestCase):
    def setUp(self):
        self.config = {
            'API_BASE_URL': 'https://fresh.ssszhuo.com',
            'ALLOW_PRODUCTION_API': 'true',
            'PRIVACY_POLICY_URL': 'https://legal.example/privacy',
            'USER_TERMS_URL': 'https://legal.example/terms',
            'LEGAL_DOCUMENT_VERSION': 'test-only',
        }

    def test_debug_unaffected(self):
        self.assertIn('skipped', validate({'CONFIGURATION': 'Debug'}))

    def test_default_missing_configuration_blocked(self):
        with self.assertRaises(ValueError): validate(env())

    def test_test_api_blocked_for_app_store(self):
        self.config['API_BASE_URL'] = 'https://rider-test.ssszhuo.com'
        with self.assertRaises(ValueError): validate(env(self.config))

    def test_local_hosts_and_http_blocked(self):
        for url in ['http://127.0.0.1:3002', 'https://192.168.110.127',
                    'https://fresh.ssszhuo.com/api', 'https://user:password@fresh.ssszhuo.com']:
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate(env({**self.config, 'API_BASE_URL': url}))

    def test_production_requires_explicit_authorization(self):
        self.config.pop('ALLOW_PRODUCTION_API')
        with self.assertRaises(ValueError): validate(env(self.config))

    def test_confirmed_configuration_accepted_offline(self):
        self.assertIn('validated', validate(env(self.config)))

    def test_legal_and_team_required(self):
        for key in ['PRIVACY_POLICY_URL','USER_TERMS_URL','LEGAL_DOCUMENT_VERSION']:
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate(env({**self.config,key:''}))
        with self.assertRaises(ValueError): validate(env(self.config, DEVELOPMENT_TEAM=''))

    def test_inspection_cannot_bypass_signing_requirements(self):
        config = {'API_BASE_URL': 'https://rider-test.ssszhuo.com'}
        self.assertIn('UNSIGNED',validate(env(config, KUAITU_IOS_LOCAL_INSPECTION='1', CODE_SIGNING_ALLOWED='NO')))
        with self.assertRaises(ValueError): validate(env(config,KUAITU_IOS_LOCAL_INSPECTION='1', CODE_SIGNING_ALLOWED='YES'))

    def test_testflight_is_explicit_and_separate(self):
        self.config.update(API_BASE_URL='https://rider-test.ssszhuo.com',
                           RIDER_DISTRIBUTION_CHANNEL='testflight', ALLOW_PRODUCTION_API='false')
        self.assertIn('validated',validate(env(self.config)))

    def test_testflight_draft_legal_mode_uses_test_urls_without_version(self):
        config = {
            'API_BASE_URL': 'https://rider-test.ssszhuo.com',
            'RIDER_DISTRIBUTION_CHANNEL': 'testflight',
            'ALLOW_PRODUCTION_API': 'false',
            'TEST_LEGAL_DRAFT': 'true',
            'PRIVACY_POLICY_URL': 'https://rider-test.ssszhuo.com/legal/privacy.html',
            'USER_TERMS_URL': 'https://rider-test.ssszhuo.com/legal/terms.html',
            'LEGAL_DOCUMENT_VERSION': '',
        }
        self.assertIn('validated', validate(env(config)))
        for invalid in [
            {**config, 'RIDER_DISTRIBUTION_CHANNEL': 'appstore'},
            {**config, 'USER_TERMS_URL': 'https://fresh.ssszhuo.com/legal/terms.html'},
            {**config, 'LEGAL_DOCUMENT_VERSION': 'unconfirmed'},
        ]:
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                validate(env(invalid))

    def test_production_api_testflight_requires_explicit_flag_and_keeps_draft_urls(self):
        config = {
            'API_BASE_URL': 'https://fresh.ssszhuo.com',
            'RIDER_DISTRIBUTION_CHANNEL': 'testflight',
            'ALLOW_PRODUCTION_API': 'true',
            'TESTFLIGHT_PRODUCTION_API': 'true',
            'TEST_LEGAL_DRAFT': 'true',
            'PRIVACY_POLICY_URL': 'https://rider-test.ssszhuo.com/legal/privacy.html',
            'USER_TERMS_URL': 'https://rider-test.ssszhuo.com/legal/terms.html',
            'LEGAL_DOCUMENT_VERSION': '',
        }
        self.assertIn('validated', validate(env(config)))
        for invalid in [
            {**config, 'TESTFLIGHT_PRODUCTION_API': 'false'},
            {**config, 'ALLOW_PRODUCTION_API': 'false'},
            {**config, 'PRIVACY_POLICY_URL': 'https://fresh.ssszhuo.com/rider/legal/privacy.html'},
            {**config, 'LEGAL_DOCUMENT_VERSION': '1.0'},
        ]:
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                validate(env(invalid))

    def test_preview_entry_and_fixed_coordinates_blocked(self):
        with self.assertRaises(ValueError): validate(env(self.config, FLUTTER_TARGET='build/preview.dart'))
        with self.assertRaises(ValueError): validate(env({**self.config,'TEST_LOCATION_MODE':'true'}))


if __name__ == '__main__': unittest.main()
