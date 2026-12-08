import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:kuaintu_rider/release_configuration.dart';
import 'package:shared_preferences/shared_preferences.dart';

const documents = LegalConfiguration(
  privacyUrl: 'https://legal.example/privacy',
  termsUrl: 'https://legal.example/terms',
  version: 'login-test-v1',
);

http.Response response(Map<String, dynamic> data) => http.Response(
  jsonEncode({'code': 200, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> mountLogin(WidgetTester tester, {bool sms = false}) async {
  SharedPreferences.setMockInitialValues({
    PrivacyConsent.preferenceKey: documents.consentIdentity,
  });
  await tester.pumpWidget(
    const MaterialApp(home: LoginPage(configuration: documents)),
  );
  await tester.pumpAndSettle();
  if (sms) {
    await tester.tap(find.text('使用短信验证码登录'));
    await tester.pumpAndSettle();
  }
  await tester.enterText(find.byType(TextField).first, '13800000001');
  await tester.ensureVisible(find.byType(Checkbox));
  await tester.tap(find.byType(Checkbox));
  await tester.pumpAndSettle();
}

Future<void> submit(WidgetTester tester) async {
  await tester.ensureVisible(find.text('登录'));
  await tester.tap(find.text('登录'));
  await tester.pumpAndSettle();
}

void main() {
  for (final sms in [false, true]) {
    testWidgets(
      '${sms ? 'SMS' : 'password'} login stores token and checks rider',
      (tester) async {
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          switch (request.url.path) {
            case '/api/auth/login-password':
            case '/api/auth/login':
              return response({'token': 'SIMULATED-LOGIN-TOKEN'});
            case '/api/user/me':
              return response({'role': 'rider'});
            case '/api/rider/orders':
              return response({'list': []});
            default:
              return response({'online': false});
          }
        });
        await http.runWithClient(() async {
          await mountLogin(tester, sms: sms);
          await tester.enterText(
            find.byType(TextField).last,
            sms ? '123456' : 'test-only-password',
          );
          await submit(tester);
          final auth = requests.first;
          expect(auth.method, 'POST');
          expect(
            auth.url.path,
            sms ? '/api/auth/login' : '/api/auth/login-password',
          );
          expect(jsonDecode(auth.body), {
            'phone': '13800000001',
            if (sms) 'code': '123456' else 'password': 'test-only-password',
          });
          expect(
            requests
                .firstWhere((r) => r.url.path == '/api/user/me')
                .headers['Authorization'],
            'Bearer SIMULATED-LOGIN-TOKEN',
          );
          expect(
            (await SharedPreferences.getInstance()).getString('rider_token'),
            'SIMULATED-LOGIN-TOKEN',
          );
          expect(find.byType(Dashboard), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }, () => client);
      },
    );
  }

  testWidgets('SMS login with no password requires authenticated first setup', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      switch (request.url.path) {
        case '/api/auth/login':
          return response({
            'token': 'SIMULATED-FIRST-LOGIN-TOKEN',
            'hasPassword': false,
          });
        case '/api/user/me':
          return response({'role': 'rider'});
        case '/api/auth/set-password':
          return response({});
        default:
          return response({});
      }
    });

    await http.runWithClient(() async {
      await mountLogin(tester, sms: true);
      await tester.enterText(find.byType(TextField).last, '123456');
      await submit(tester);

      expect(find.text('设置登录密码'), findsOneWidget);
      final passwordFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(passwordFields.first, 'test-only-secret');
      await tester.enterText(passwordFields.last, 'test-only-secret');
      await tester.tap(find.text('设置密码'));
      await tester.pumpAndSettle();

      final setPassword = requests.singleWhere(
        (request) => request.url.path == '/api/auth/set-password',
      );
      expect(setPassword.method, 'POST');
      expect(
        setPassword.headers['Authorization'],
        'Bearer SIMULATED-FIRST-LOGIN-TOKEN',
      );
      expect(jsonDecode(setPassword.body), {'password': 'test-only-secret'});
      expect(find.byType(Dashboard), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getKeys(),
        containsAll(['rider_token', PrivacyConsent.preferenceKey]),
      );
      expect(
        (await SharedPreferences.getInstance()).getKeys(),
        isNot(contains('password')),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }, () => client);
  });

  testWidgets('canceling first password setup discards login token', (
    tester,
  ) async {
    await http.runWithClient(
      () async {
        await mountLogin(tester, sms: true);
        await tester.enterText(find.byType(TextField).last, '123456');
        await submit(tester);
        expect(find.text('设置登录密码'), findsOneWidget);
        await tester.tap(find.text('退出登录'));
        await tester.pumpAndSettle();
        expect(find.byType(Dashboard), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString('rider_token'),
          isNull,
        );
      },
      () => MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            return response({
              'token': 'SIMULATED-FIRST-LOGIN-TOKEN',
              'hasPassword': false,
            });
          case '/api/user/me':
            return response({'role': 'rider'});
          default:
            return response({});
        }
      }),
    );
  });

  testWidgets('non-rider cannot retain token or enter dashboard', (
    tester,
  ) async {
    await http.runWithClient(
      () async {
        await mountLogin(tester);
        await tester.enterText(
          find.byType(TextField).last,
          'test-only-password',
        );
        await submit(tester);
        expect(find.text('该手机号尚未开通骑手权限，请联系运营人员'), findsOneWidget);
        expect(find.byType(Dashboard), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString('rider_token'),
          isNull,
        );
      },
      () => MockClient(
        (r) async => response(
          r.url.path == '/api/user/me'
              ? {'role': 'user'}
              : {'token': 'SIMULATED'},
        ),
      ),
    );
  });

  testWidgets('password failure remains on login and shows server error', (
    tester,
  ) async {
    await http.runWithClient(
      () async {
        await mountLogin(tester);
        await tester.enterText(
          find.byType(TextField).last,
          'test-only-password',
        );
        await submit(tester);
        expect(find.text('密码不正确，请使用验证码登录'), findsOneWidget);
        expect(find.byType(Dashboard), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString('rider_token'),
          isNull,
        );
      },
      () => MockClient(
        (_) async => http.Response(
          jsonEncode({'code': 400, 'message': '密码不正确，请使用验证码登录'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
  });

  testWidgets('SMS mode still sends existing verification request', (
    tester,
  ) async {
    http.Request? sent;
    await http.runWithClient(
      () async {
        await mountLogin(tester, sms: true);
        await tester.ensureVisible(find.text('获取验证码'));
        await tester.tap(find.text('获取验证码'));
        await tester.pumpAndSettle();
        expect(sent?.url.path, '/api/auth/send-code');
        expect(jsonDecode(sent!.body), {'phone': '13800000001'});
        expect(find.text('验证码已发送'), findsOneWidget);
      },
      () => MockClient((request) async {
        sent = request;
        return response({});
      }),
    );
  });

  for (final sms in [false, true]) {
    testWidgets(
      '${sms ? 'SMS' : 'password'} profile failure discards new token',
      (tester) async {
        await http.runWithClient(
          () async {
            await mountLogin(tester, sms: sms);
            await tester.enterText(
              find.byType(TextField).last,
              sms ? '123456' : 'test-only-password',
            );
            await submit(tester);
            expect(find.byType(Dashboard), findsNothing);
            expect(find.textContaining('HTTP 503'), findsOneWidget);
            expect(
              (await SharedPreferences.getInstance()).getString('rider_token'),
              isNull,
            );
          },
          () => MockClient(
            (r) async => r.url.path == '/api/user/me'
                ? http.Response('unavailable', 503)
                : response({'token': 'SIMULATED-NEW-TOKEN'}),
          ),
        );
      },
    );
  }
}
