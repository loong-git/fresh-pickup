#!/usr/bin/env python3
"""Offline Xcode gate. Never resolves hosts, registers certificates or uploads."""
import base64
import os
import sys
from urllib.parse import urlsplit


def https_url(value):
    try:
        u = urlsplit(value)
        return (u.scheme == 'https' and bool(u.hostname) and '.' in u.hostname
                and not u.hostname.endswith('.local')
                and not u.hostname.replace('.', '').isdigit()
                and u.username is None and u.password is None
                and u.port in (None, 443))
    except ValueError:
        return False


def parse_dart_defines(raw):
    defines = {}
    if not raw:
        return defines
    for encoded in filter(None, raw.split(',')):
        decoded = base64.b64decode(encoded, validate=True).decode()
        # Flutter 3.50+ packs the whole --dart-define chain into one base64
        # blob: the first pair is unprefixed ("KEY=VALUE") and the rest are
        # space-prefixed ("--dart-define=KEY=VALUE"). Older Flutter versions
        # emitted one comma-separated base64 token per pair.
        parts = decoded.split(' --dart-define=')
        if '=' in parts[0]:
            k, v = parts[0].split('=', 1)
            defines[k] = v
        for part in parts[1:]:
            if '=' in part:
                k, v = part.split('=', 1)
                defines[k] = v
    return defines


def validate(env):
    if 'release' not in env.get('CONFIGURATION', '').lower():
        return 'Non-Release configuration: distribution gate skipped.'
    try:
        defines = parse_dart_defines(env.get('DART_DEFINES', ''))
    except (ValueError, UnicodeError):
        raise ValueError('Invalid DART_DEFINES encoding.') from None
    target = env.get('FLUTTER_TARGET', 'lib/main.dart').replace('\\', '/')
    if target != 'lib/main.dart' and not target.endswith('/lib/main.dart'):
        raise ValueError('Release must use the existing lib/main.dart entry point.')
    if defines.get('TEST_LOCATION_MODE', '').lower() == 'true':
        raise ValueError('Release must not use fixed test coordinates.')
    api = defines.get('API_BASE_URL', '')
    if not https_url(api):
        raise ValueError('Release requires an explicitly configured HTTPS API_BASE_URL.')
    u = urlsplit(api)
    if u.path or u.query or u.fragment:
        raise ValueError('API_BASE_URL must be an origin without path, query or fragment.')
    if env.get('KUAITU_IOS_LOCAL_INSPECTION') == '1':
        if env.get('CODE_SIGNING_ALLOWED') != 'NO':
            raise ValueError('Local inspection is permitted only with CODE_SIGNING_ALLOWED=NO.')
        if u.hostname != 'rider-test.ssszhuo.com':
            raise ValueError('Unsigned local inspection requires the independent test hostname.')
        if defines.get('ALLOW_PRODUCTION_API') == 'true':
            raise ValueError('Local inspection cannot authorize the production API.')
        return 'UNSIGNED LOCAL INSPECTION ONLY: not installable or uploadable; legal gate remains active.'
    channel = defines.get('RIDER_DISTRIBUTION_CHANNEL', 'appstore')
    if channel not in ('appstore', 'testflight'):
        raise ValueError('RIDER_DISTRIBUTION_CHANNEL must be appstore or testflight.')
    production_testflight = defines.get('TESTFLIGHT_PRODUCTION_API') == 'true'
    if production_testflight and channel != 'testflight':
        raise ValueError('TESTFLIGHT_PRODUCTION_API is allowed only for TestFlight builds.')
    if channel == 'testflight' and production_testflight:
        if defines.get('ALLOW_PRODUCTION_API') != 'true':
            raise ValueError('Production API TestFlight requires explicit ALLOW_PRODUCTION_API=true.')
    expected = 'fresh.ssszhuo.com' if channel == 'appstore' or production_testflight else 'rider-test.ssszhuo.com'
    if u.hostname != expected:
        raise ValueError('API host does not match the selected distribution channel.')
    if channel == 'appstore' and defines.get('ALLOW_PRODUCTION_API') != 'true':
        raise ValueError('App Store production API requires explicit ALLOW_PRODUCTION_API=true.')
    if channel == 'testflight' and defines.get('ALLOW_PRODUCTION_API') == 'true' and not production_testflight:
        raise ValueError('Production API TestFlight requires the explicit TESTFLIGHT_PRODUCTION_API=true flag.')
    test_draft = defines.get('TEST_LEGAL_DRAFT', '').lower() == 'true'
    if test_draft:
        if channel != 'testflight':
            raise ValueError('Test legal drafts are allowed only in TestFlight builds.')
        if defines.get('LEGAL_DOCUMENT_VERSION', '').strip():
            raise ValueError('Test legal drafts must not claim a formal legal version.')
        expected_urls = {
            'PRIVACY_POLICY_URL': 'https://rider-test.ssszhuo.com/legal/privacy.html',
            'USER_TERMS_URL': 'https://rider-test.ssszhuo.com/legal/terms.html',
        }
        if any(defines.get(key) != value for key, value in expected_urls.items()):
            raise ValueError('TestFlight draft URLs must use the published test pages.')
    else:
        if not all(https_url(defines.get(key, '')) for key in ('PRIVACY_POLICY_URL', 'USER_TERMS_URL')):
            raise ValueError('Distribution requires confirmed HTTPS privacy and terms URLs.')
        if not defines.get('LEGAL_DOCUMENT_VERSION', '').strip():
            raise ValueError('Distribution requires LEGAL_DOCUMENT_VERSION.')
    if not env.get('DEVELOPMENT_TEAM', '').strip():
        raise ValueError('A user-confirmed DEVELOPMENT_TEAM is required for distribution.')
    return 'Offline release configuration validated; signing, live API and compliance still require verification.'


if __name__ == '__main__':
    try:
        print(validate(os.environ))
    except ValueError as error:
        print('error: ' + str(error), file=sys.stderr)
        sys.exit(1)
