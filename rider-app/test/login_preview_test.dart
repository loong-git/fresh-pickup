import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final viewport in [
    const Size(393, 852),
    const Size(320, 568),
    const Size(430, 932),
  ]) {
    testWidgets('login controls fit $viewport viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('登录'), findsOneWidget);
      expect(find.text('使用短信验证码登录'), findsOneWidget);
      final button = tester.getRect(find.text('登录'));
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(viewport.width));
      expect(button.bottom, lessThan(viewport.height));
      await tester.tap(find.text('使用短信验证码登录'));
      await tester.pumpAndSettle();
      expect(find.text('获取验证码'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('keyboard and large text allow scrolling to login controls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const LoginPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('使用短信验证码登录'));
    await tester.tap(find.text('使用短信验证码登录'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('获取验证码'));
    expect(find.text('获取验证码').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
