import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/format.dart';

/// Add money sheet body (shown via showAmSheet from the wallet). Returns the chosen amount via Navigator.pop;
/// the wallet screen runs the Razorpay payment.
class AddFundSheet extends StatefulWidget {
  final double currentBalance;
  final double? initialAmount;
  const AddFundSheet({super.key, this.currentBalance = 0, this.initialAmount});

  // Server limits (payments/razorpay/create-order)
  static const min = 10.0, max = 50000.0;

  @override
  State<AddFundSheet> createState() => _AddFundSheetState();
}

class _AddFundSheetState extends State<AddFundSheet> {
  late final _amount = TextEditingController(
      text: '${(widget.initialAmount ?? 500).ceil().clamp(AddFundSheet.min.toInt(), AddFundSheet.max.toInt())}');
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final v = double.tryParse(_amount.text.trim());
    if (v == null || v < AddFundSheet.min || v > AddFundSheet.max) {
      setState(() => _error = 'Enter an amount between ₹10 and ₹50,000');
      return;
    }
    Navigator.pop(context, v);
  }

  void _add(int by) => setState(() {
        final next = ((int.tryParse(_amount.text) ?? 0) + by).clamp(0, AddFundSheet.max.toInt());
        _amount.text = '$next';
        _error = null;
      });

  @override
  Widget build(BuildContext context) {
    final b = widget.currentBalance;
    final v = double.tryParse(_amount.text) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Current balance ${rupees(b)}', style: const TextStyle(fontSize: 12.5, color: B.mute)),
      const SizedBox(height: 12),
      AmField(
        label: 'Amount',
        controller: _amount,
        hint: '500',
        autofocus: true,
        prefix: const AmPrefixText('₹'),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
        helper: 'Between ₹10 and ₹50,000 per top-up',
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _submit(),
      ),
      if (_error != null) ...[const SizedBox(height: 6), AmNote(_error!, tone: AmTone.danger, icon: Icons.error_outline)],
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final a in [100, 500, 1000])
          ActionChip(
            label: Text('+₹$a'),
            onPressed: () => _add(a),
            backgroundColor: B.fill,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: B.ink),
          ),
      ]),
      const SizedBox(height: 12),
      // ponytail: no GST line — the Razorpay order is for exactly this amount (no tax is added server-side).
      AmKv(rows: [('Added to wallet', rupees(v))], total: ('You pay', rupees(v))),
      const SizedBox(height: 14),
      AmButton('Pay ${rupees(v)}', onPressed: _submit),
      const SizedBox(height: 10),
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.shield_outlined, size: 14, color: B.mute),
        SizedBox(width: 4),
        Flexible(child: Text('Secured by Razorpay · UPI, cards, net banking', style: TextStyle(fontSize: 11.5, color: B.mute))),
      ]),
    ]);
  }
}
