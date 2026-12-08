import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuaintu_rider/account_closure.dart';

class FakeClosureGateway implements RiderClosureGateway {
  List<String> blockers = [];
  int submissions = 0;
  final keys = <String>[];
  Completer<String>? pending;
  String id = 'SIMULATED-REQUEST-1';
  bool fail = false;
  @override
  Future<List<String>> checkEligibility() async => blockers;
  @override
  Future<void> sendVerificationCode() async {}
  @override
  Future<String> submit({
    required String code,
    required String idempotencyKey,
  }) async {
    submissions++;
    keys.add(idempotencyKey);
    if (fail) throw StateError('simulated network failure');
    return pending?.future ?? id;
  }
}

void main() {
  test(
    'blocks pending tasks and requires verification plus explicit confirmation',
    () async {
      final gateway = FakeClosureGateway()..blockers = ['存在配送中任务'];
      final flow = RiderClosureFlow(gateway);
      await flow.check();
      await flow.sendCode();
      expect(flow.codeSent, isFalse);
      await expectLater(
        flow.submit('123456', confirmed: true),
        throwsStateError,
      );
      expect(gateway.submissions, 0);
      gateway.blockers = [];
      await flow.check();
      await flow.sendCode();
      await expectLater(
        flow.submit('123456', confirmed: false),
        throwsStateError,
      );
      expect(gateway.submissions, 0);
    },
  );

  test(
    'duplicate submission is disabled; server acknowledgement required',
    () async {
      final gateway = FakeClosureGateway()..pending = Completer<String>();
      final flow = RiderClosureFlow(gateway);
      await flow.check();
      await flow.sendCode();
      final first = flow.submit('123456', confirmed: true);
      await flow.submit('123456', confirmed: true);
      expect(gateway.submissions, 1);
      expect(flow.requestId, isNull);
      gateway.pending!.complete('SIMULATED-1');
      await first;
      expect(flow.requestId, 'SIMULATED-1');
      await flow.submit('123456', confirmed: true);
      expect(gateway.submissions, 1);
    },
  );

  test(
    'network failure stays unsubmitted and retry reuses idempotency key',
    () async {
      final gateway = FakeClosureGateway()..fail = true;
      final flow = RiderClosureFlow(gateway);
      await flow.check();
      await flow.sendCode();
      await expectLater(
        flow.submit('123456', confirmed: true),
        throwsStateError,
      );
      expect(flow.requestId, isNull);
      expect(flow.busy, isFalse);
      gateway.fail = false;
      await flow.submit('123456', confirmed: true);
      expect(gateway.keys.toSet(), hasLength(1));
    },
  );

  test('empty server response must not become a successful request', () async {
    final gateway = FakeClosureGateway()..id = '';
    final flow = RiderClosureFlow(gateway);
    await flow.check();
    await flow.sendCode();
    await expectLater(flow.submit('123456', confirmed: true), throwsStateError);
    expect(flow.requestId, isNull);
  });
}
