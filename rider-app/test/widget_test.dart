import 'package:flutter_test/flutter_test.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('requires an allowed API target before showing login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const RiderApp());
    await tester.pumpAndSettle();
    expect(find.text('隐私与服务协议'), findsOneWidget);
    expect(find.text('登录骑手端'), findsNothing);
    expect(find.text('隐私政策'), findsOneWidget);
    expect(find.text('用户服务协议'), findsOneWidget);
  });
}
