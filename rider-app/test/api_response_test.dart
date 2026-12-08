import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kuaintu_rider/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('HTTP errors cannot be mistaken for successful JSON payloads', () async {
    await http.runWithClient(
      () async {
        await expectLater(
          Api.call('/api/rider/orders'),
          throwsA(predicate((e) => e.toString().contains('HTTP 403'))),
        );
      },
      () =>
          MockClient((_) async => http.Response('{"code":200,"data":{}}', 403)),
    );
  });
  test('non-JSON unauthorized response is reported without parsing or leaking HTML', () async {
    await http.runWithClient(
      () async {
        await expectLater(
          Api.call('/api/rider/orders'),
          throwsA(
            predicate(
              (e) =>
                  e.toString().contains('HTTP 401') &&
                  !e.toString().contains('private error'),
            ),
          ),
        );
      },
      () => MockClient(
        (_) async => http.Response('<html>private error</html>', 401),
      ),
    );
  });
}
