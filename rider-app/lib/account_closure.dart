/// Contract only: no live backend or data-deletion implementation is enabled.
abstract interface class RiderClosureGateway {
  Future<List<String>> checkEligibility();
  Future<void> sendVerificationCode();
  Future<String> submit({required String code, required String idempotencyKey});
}

class RiderClosureFlow {
  RiderClosureFlow(this.gateway);
  final RiderClosureGateway gateway;
  bool busy = false;
  bool checked = false;
  bool codeSent = false;
  List<String> blockers = const [];
  String? requestId;
  final String _idempotencyKey =
      'rider-closure-${DateTime.now().microsecondsSinceEpoch}';

  Future<void> check() async {
    if (busy || requestId != null) return;
    busy = true;
    checked = false;
    codeSent = false;
    try {
      blockers = await gateway.checkEligibility();
      checked = true;
    } finally {
      busy = false;
    }
  }

  Future<void> sendCode() async {
    if (busy || !checked || blockers.isNotEmpty || requestId != null) return;
    busy = true;
    codeSent = false;
    try {
      await gateway.sendVerificationCode();
      codeSent = true;
    } finally {
      busy = false;
    }
  }

  Future<void> submit(String code, {required bool confirmed}) async {
    if (busy || requestId != null) return;
    if (!checked ||
        blockers.isNotEmpty ||
        !codeSent ||
        !confirmed ||
        !RegExp(r'^\d{6}$').hasMatch(code)) {
      throw StateError('请完成条件检查、验证码核验及二次确认');
    }
    busy = true;
    try {
      final id = await gateway.submit(
        code: code,
        idempotencyKey: _idempotencyKey,
      );
      if (id.trim().isEmpty) throw StateError('服务端未返回申请编号，不能认定提交成功');
      requestId = id;
    } finally {
      busy = false;
    }
  }
}
