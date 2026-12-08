// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaintu_rider/dispatch_invitation.dart';

void main() {
  testWidgets('expired invitation cannot be accepted or rejected', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DispatchInvitationDialog(
          orderId: 'expired',
          address: 'test',
          canAccept: true,
          expiresAtMillis: DateTime.now().millisecondsSinceEpoch - 1000,
          onAccept: () async {
            calls++;
            return true;
          },
          onReject: () async {
            calls++;
            return true;
          },
        ),
      ),
    );
    expect(find.text('确认接单'), findsNothing);
    expect(find.text('拒绝派单'), findsNothing);
    expect(calls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('in-flight acceptance disables duplicate taps and refusal', (
    tester,
  ) async {
    var calls = 0;
    final pending = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        home: DispatchInvitationDialog(
          orderId: 'live',
          address: 'test',
          canAccept: true,
          expiresAtMillis: DateTime.now().millisecondsSinceEpoch + 30000,
          onAccept: () {
            calls++;
            return pending.future;
          },
          onReject: () async {
            calls++;
            return false;
          },
        ),
      ),
    );
    await tester.tap(find.text('确认接单'));
    await tester.pump();
    await tester.tap(find.text('确认接单'));
    await tester.tap(find.text('拒绝派单'));
    expect(calls, 1);
    pending.complete(false);
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
