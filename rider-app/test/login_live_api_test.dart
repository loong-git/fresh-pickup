// Opt-in only. Uses existing local test accounts; never contacts a public host.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:kuaintu_rider/release_configuration.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalHttpOverrides extends HttpOverrides {}

const enabled = bool.fromEnvironment('RUN_LOCAL_LOGIN_TEST');
const sessionFile = String.fromEnvironment('LOGIN_TEST_SESSION_FILE');
const documents = LegalConfiguration(
  privacyUrl: 'https://legal.example/privacy',
  termsUrl: 'https://legal.example/terms',
  version: 'local-login-verification-only',
);

void main() {
  for (final sms in [false, true]) {
    testWidgets(
      'real local ${sms ? 'SMS' : 'password'} login and session restore',
      (tester) async {
        expect(apiBase, 'http://127.0.0.1:3002');
        final session = jsonDecode(
          File(sessionFile).readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(session['baseUrl'], apiBase);
        expect(session['riderId'], 4);
        SharedPreferences.setMockInitialValues({
          PrivacyConsent.preferenceKey: documents.consentIdentity,
        });
        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              const MaterialApp(home: LoginPage(configuration: documents)),
            );
            await tester.pumpAndSettle();
            if (sms) {
              await tester.tap(find.text('使用短信验证码登录'));
              await tester.pumpAndSettle();
            }
            await tester.enterText(
              find.byType(TextField).first,
              session['phone'] as String,
            );
            await tester.enterText(
              find.byType(TextField).last,
              session[sms ? 'mockCode' : 'password'] as String,
            );
            await tester.ensureVisible(find.byType(Checkbox));
            await tester.tap(find.byType(Checkbox));
            await tester.pumpAndSettle();
            final dynamic state = tester.state(find.byType(LoginPage));
            await tester.runAsync(() async {
              if (sms) {
                await state.send();
                expect(state.message, '验证码已发送');
                await state.login();
              } else {
                await state.loginWithPassword();
              }
            });
            await tester.runAsync(() async {
              await tester.pump();
              await Future<void>.delayed(const Duration(milliseconds: 300));
              await tester.pump();
            });
            await tester.pumpAndSettle();
            if (find.byType(Dashboard).evaluate().isEmpty) {
              fail('Local backend login did not complete: ${state.message}');
            }
            expect(find.byType(Dashboard), findsOneWidget);
            final prefs = await SharedPreferences.getInstance();
            final stored = prefs.getString('rider_token');
            expect(stored != null && stored.isNotEmpty, isTrue);
            // Recreate the entry widget with persisted preferences; do not log credentials.
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
            await tester.runAsync(() async {
              await tester.pumpWidget(const MaterialApp(home: EntryPage()));
              await Future<void>.delayed(const Duration(milliseconds: 300));
              await tester.pump();
              await Future<void>.delayed(const Duration(milliseconds: 300));
              await tester.pump();
            });
            await tester.pumpAndSettle();
            expect(find.byType(Dashboard), findsOneWidget);
            expect(prefs.getString('rider_token') == stored, isTrue);
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
          },
          () => HttpOverrides.runWithHttpOverrides(
            () => IOClient(
              HttpClient()
                ..findProxy = ((_) => 'DIRECT')
                ..connectionTimeout = const Duration(seconds: 5),
            ),
            _LocalHttpOverrides(),
          ),
        );
      },
      skip: !enabled,
    );
  }
}
