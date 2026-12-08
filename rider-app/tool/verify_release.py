#!/usr/bin/env python3
"""Inspect locally; install/launch only with --install --serial DEVICE.

Never signs, generates keys, uninstalls an App, calls an API or accepts licenses.
Unsigned inspection is explicitly separate from installability validation.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys


def run(args, timeout=25, check=True):
    env = os.environ.copy()
    bundled_java = Path('/Applications/Android Studio.app/Contents/jbr/Contents/Home')
    if not env.get('JAVA_HOME') and bundled_java.is_dir():
        env['JAVA_HOME'] = str(bundled_java)
    result = subprocess.run([str(a) for a in args], capture_output=True,
                            text=True, timeout=timeout, env=env)
    if check and result.returncode:
        raise RuntimeError(f'{Path(str(args[0])).name} failed (exit {result.returncode}); '
                           'check device authorization, signature compatibility and SDK tools. '
                           'No uninstall or destructive recovery was attempted.')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path)
    parser.add_argument('--sdk', type=Path, default=Path(os.environ.get(
        'ANDROID_SDK_ROOT', os.environ.get('ANDROID_HOME', str(Path.home() / 'Library/Android/sdk')))))
    parser.add_argument('--allow-unsigned-inspection', action='store_true')
    parser.add_argument('--install', action='store_true', help='Explicitly install and launch on the selected device')
    parser.add_argument('--serial')
    args = parser.parse_args()
    apk = args.apk.resolve(strict=True)
    candidates = [p for p in (args.sdk / 'build-tools').iterdir() if (p / 'aapt').is_file()]
    build_tools = max(candidates, key=lambda p: tuple(int(x) for x in re.findall(r'\d+', p.name)))
    aapt = build_tools / 'aapt'
    badging = run([aapt, 'dump', 'badging', apk]).stdout
    package = re.search(r"package: name='([^']+)'", badging)
    if not package or package[1] != 'com.kuaintu.kuaintu_rider':
        raise RuntimeError('Wrong project/package; refusing to continue.')
    permissions = run([aapt, 'dump', 'permissions', apk]).stdout
    manifest = run([aapt, 'dump', 'xmltree', apk, 'AndroidManifest.xml']).stdout
    if 'android.permission.INTERNET' not in permissions:
        raise RuntimeError('INTERNET is missing from the actual APK.')
    if 'application-debuggable' in badging or re.search(r'android:debuggable[^\n]*0xffffffff', manifest):
        raise RuntimeError('This is a debuggable artifact, not a Release build.')
    if not re.search(r'android:usesCleartextTraffic[^\n]*0x0\b', manifest):
        raise RuntimeError('Release must explicitly prohibit cleartext HTTP.')
    if 'android.permission.ACCESS_BACKGROUND_LOCATION' in permissions:
        raise RuntimeError('Unexpected always/background location permission; review before installation.')
    signature = run([build_tools / 'apksigner', 'verify', '--print-certs', apk], check=False)
    signed = signature.returncode == 0
    debug_signer = 'CN=Android Debug' in signature.stdout
    if debug_signer:
        raise RuntimeError('Debug certificate detected; do not use this as a store Release.')
    if not signed and not args.allow_unsigned_inspection:
        raise RuntimeError('Unsigned APK: cannot install. Supply an approved signed APK; this tool never signs.')
    # ZIP alignment is one check; ELF LOAD segment compatibility remains separate.
    alignment = run([build_tools / 'zipalign', '-c', '-P', '16', '4', apk], check=False)
    report = {
        'apk': str(apk), 'bytes': apk.stat().st_size,
        'sha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
        'package': package[1], 'internet': True, 'cleartext': False,
        'debuggable': False, 'signature_verified': signed,
        'zip_alignment_16kb': alignment.returncode == 0,
        'elf_16kb_compatibility': 'not_verified',
        'installation': 'not_requested', 'business_api': 'not_tested',
    }
    if args.install:
        if not signed or not args.serial:
            raise RuntimeError('Installation requires a signed APK and an explicit --serial; no device was modified.')
        adb = args.sdk / 'platform-tools/adb'
        prefix = [adb, '-s', args.serial]
        if run(prefix + ['get-state']).stdout.strip() != 'device':
            raise RuntimeError('Device is not authorized/available.')
        install = run(prefix + ['install', '-r', apk], timeout=60)
        if 'Success' not in install.stdout:
            raise RuntimeError('No install success receipt; do not uninstall the existing App.')
        launch = run(prefix + ['shell', 'am', 'start', '-W', '-n',
                               'com.kuaintu.kuaintu_rider/.MainActivity'])
        if 'Status: ok' not in launch.stdout:
            raise RuntimeError('Launch was not confirmed.')
        pid = run(prefix + ['shell', 'pidof', 'com.kuaintu.kuaintu_rider']).stdout.strip()
        report['installation'] = 'installed_and_process_running' if pid else 'launch_unconfirmed'
        report['privacy_and_login'] = 'manual_verification_required'
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
        print(f'FAILED: {error}', file=sys.stderr)
        sys.exit(1)
