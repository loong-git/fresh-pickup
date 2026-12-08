import 'dart:async';

import 'package:flutter/material.dart';

class DispatchInvitationDialog extends StatefulWidget {
  const DispatchInvitationDialog({
    super.key,
    required this.orderId,
    required this.address,
    required this.canAccept,
    required this.expiresAtMillis,
    required this.onAccept,
    required this.onReject,
    this.storeName,
    this.deliverySlotStart,
    this.deliverySlotEnd,
  });
  final String orderId, address;
  final bool canAccept;
  final int? expiresAtMillis;
  final Future<bool> Function() onAccept, onReject;
  final String? storeName, deliverySlotStart, deliverySlotEnd;
  @override
  State<DispatchInvitationDialog> createState() =>
      _DispatchInvitationDialogState();
}

class _DispatchInvitationDialogState extends State<DispatchInvitationDialog> {
  Timer? timer;
  bool busy = false;
  int? get remaining => widget.expiresAtMillis == null
      ? null
      : ((widget.expiresAtMillis! - DateTime.now().millisecondsSinceEpoch) /
                1000)
            .ceil();
  bool get available =>
      widget.canAccept && (remaining == null || remaining! > 0);
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> perform(Future<bool> Function() action) async {
    if (busy || !available) return;
    setState(() => busy = true);
    try {
      if (await action() && mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(available ? '新配送订单' : '配送订单'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('订单 ${widget.orderId}'),
        const SizedBox(height: 8),
        if (widget.storeName?.trim().isNotEmpty == true)
          Text(
            widget.storeName!,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        if (widget.storeName?.trim().isNotEmpty == true)
          const SizedBox(height: 6),
        Text(widget.address),
        const SizedBox(height: 8),
        if (widget.deliverySlotStart != null || widget.deliverySlotEnd != null)
          Text(
            '配送时段：${widget.deliverySlotStart ?? '--:--'} - ${widget.deliverySlotEnd ?? '--:--'}',
          ),
        const SizedBox(height: 6),
        const Text('配送费：按骑手费率结算'),
        const SizedBox(height: 8),
        Text(
          available
              ? (remaining == null ? '请确认接单' : '请在 $remaining 秒内确认')
              : '邀请已失效或订单已接单，请查看最新列表',
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
      if (available)
        TextButton(
          onPressed: busy ? null : () => perform(widget.onReject),
          child: const Text('拒绝派单'),
        ),
      if (available)
        FilledButton(
          onPressed: busy ? null : () => perform(widget.onAccept),
          child: const Text('确认接单'),
        ),
    ],
  );
}
