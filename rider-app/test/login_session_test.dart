import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response reply(int code, Map<String, dynamic> data) => http.Response(
  jsonEncode({'code': code, 'data': data, 'message': '请先登录'}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('saved token is checked before restoring dashboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'rider_token': 'SAVED-TEST-TOKEN'});
    final paths = <String>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: EntryPage()));
        await tester.pumpAndSettle();
        expect(paths.first, '/api/user/me');
        expect(find.byType(Dashboard), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
      () => MockClient((r) async {
        paths.add(r.url.path);
        expect(r.headers['Authorization'], 'Bearer SAVED-TEST-TOKEN');
        return reply(
          200,
          r.url.path == '/api/user/me' ? {'role': 'rider'} : {'list': []},
        );
      }),
    );
  });

  for (final status in [401, 403]) {
    testWidgets('business $status clears saved session before showing login', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'rider_token': 'INVALID-TEST-TOKEN',
        'rider_online_desired': true,
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: EntryPage()));
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.byType(Dashboard), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('rider_token'), isNull);
        expect(prefs.getBool('rider_online_desired'), isFalse);
        if (status == 401) expect(find.text('登录状态已失效，请重新登录'), findsOneWidget);
      }, () => MockClient((_) async => reply(status, {})));
    });
  }

  testWidgets('non-rider saved session cannot restore dashboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'rider_token': 'NON-RIDER'});
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: EntryPage()));
      await tester.pumpAndSettle();
      expect(find.text('该手机号尚未开通骑手权限，请联系运营人员'), findsOneWidget);
      expect(find.byType(Dashboard), findsNothing);
      expect(
        (await SharedPreferences.getInstance()).getString('rider_token'),
        isNull,
      );
    }, () => MockClient((_) async => reply(200, {'role': 'user'})));
  });

  testWidgets('temporary server failure retains token and supports retry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'rider_token': 'SAVED-TEST-TOKEN'});
    var unavailable = true;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: EntryPage()));
        await tester.pumpAndSettle();
        expect(find.text('重试'), findsOneWidget);
        expect(find.byType(Dashboard), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString('rider_token'),
          'SAVED-TEST-TOKEN',
        );
        unavailable = false;
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(find.byType(Dashboard), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
      () => MockClient(
        (r) async => unavailable
            ? http.Response('unavailable', 503)
            : reply(
                200,
                r.url.path == '/api/user/me' ? {'role': 'rider'} : {'list': []},
              ),
      ),
    );
  });
}
