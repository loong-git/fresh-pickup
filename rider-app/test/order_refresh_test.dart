import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:kuaintu_rider/release_configuration.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('requesting an SMS before consent never calls the backend', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: LoginPage()));
        await tester.tap(find.text('使用短信验证码登录'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '13800000001');
        await tester.ensureVisible(find.text('获取验证码'));
        await tester.tap(find.text('获取验证码'));
        await tester.pumpAndSettle();
        expect(calls, 0);
        expect(find.text('请先阅读并同意正式协议和隐私政策'), findsOneWidget);
      },
      () => MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('login page switches between password and SMS modes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    expect(find.text('密码'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isTrue,
    );

    await tester.tap(find.byTooltip('显示密码'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );

    await tester.tap(find.text('使用短信验证码登录'));
    await tester.pumpAndSettle();
    expect(find.text('短信验证码'), findsOneWidget);
    expect(find.text('获取验证码'), findsOneWidget);
    expect(find.text('使用密码登录'), findsOneWidget);
  });

  const documents = LegalConfiguration(
    privacyUrl: 'https://legal.example/privacy',
    termsUrl: 'https://legal.example/terms',
    version: 'test-v1',
  );

  testWidgets(
    'missing documents block consent and do not mount business screens',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'rider_token': 'SIMULATED',
        'rider_online_desired': true,
      });
      var builds = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PrivacyGate(
            configuration: const LegalConfiguration(
              privacyUrl: '',
              termsUrl: '',
              version: '',
            ),
            child: Builder(
              builder: (_) {
                builds++;
                return const Text('business');
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('不同意'));
      await tester.pumpAndSettle();
      expect(builds, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('rider_online_desired'), isFalse);
      expect(prefs.getString(PrivacyConsent.preferenceKey), isNull);
    },
  );

  testWidgets(
    'agreement persists exact document version before business mounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyGate(configuration: documents, child: Text('business')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('business'), findsNothing);
      await tester.tap(find.text('同意并继续'));
      await tester.pumpAndSettle();
      expect(find.text('business'), findsOneWidget);
      expect(await PrivacyConsent.isCurrent(documents), isTrue);
      expect(
        await PrivacyConsent.isCurrent(
          const LegalConfiguration(
            privacyUrl: 'https://legal.example/privacy',
            termsUrl: 'https://legal.example/terms',
            version: 'test-v2',
          ),
        ),
        isFalse,
      );
    },
  );

  testWidgets('legal link opens only the configured HTTPS document', (
    tester,
  ) async {
    MethodCall? call;
    const channel = MethodChannel('kuaintu_rider/permissions');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      value,
    ) async {
      call = value;
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LegalLinks(configuration: documents)),
      ),
    );
    await tester.tap(find.text('隐私政策'));
    await tester.pumpAndSettle();
    expect(call?.method, 'openLegalDocument');
    expect(call?.arguments['url'], documents.privacyUrl);
  });

  testWidgets('unconnected account closure cannot claim submission success', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RiderAccountClosurePage()));
    expect(find.textContaining('需先核对配送中任务'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.textContaining('申请已受理'), findsNothing);
  });

  testWidgets('resuming shows a newly dispatched order before accepted tasks', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var orderRequests = 0;
    var includeNewOrder = false;
    final client = MockClient((request) async {
      Map<String, dynamic> data = {};
      if (request.url.path == '/api/rider/orders') {
        orderRequests++;
        data = {
          'list': [
            {
              'orderId': 'OLD-ACCEPTED',
              'deliveryStatus': 'accepted',
              'deliveryAddress': 'Old address',
            },
            if (includeNewOrder)
              {
                'orderId': 'NEW-DISPATCH',
                'deliveryStatus': 'awaiting_assignment',
                'deliveryAddress': 'New address',
              },
          ],
        };
      } else if (request.url.path == '/api/rider/presence') {
        data = {'isOnline': false};
      }
      return http.Response(
        jsonEncode({'code': 200, 'data': data}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const MaterialApp(home: Dashboard()));
      await tester.pumpAndSettle();
      expect(orderRequests, 1);
      expect(find.text('订单 NEW-DISPATCH'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      includeNewOrder = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(orderRequests, 2);
      // The new task is visible without tapping refresh, ahead of the old task.
      expect(find.text('订单 NEW-DISPATCH'), findsOneWidget);
      expect(find.text('待接单'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
