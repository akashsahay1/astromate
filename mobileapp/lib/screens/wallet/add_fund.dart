import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../common/design/account_widgets.dart';

/// Add Fund in the client design (Lovable profile "fund" sheet). Returns the chosen amount via Navigator.pop;
/// the wallet screen runs the Razorpay payment.
class AddFundScreen extends StatefulWidget {
  final double currentBalance;
  final double? initialAmount;
  const AddFundScreen({super.key, this.currentBalance = 0, this.initialAmount});

  // Server limits (payments/razorpay/create-order)
  static const min = 10.0, max = 50000.0;

  @override
  State<AddFundScreen> createState() => _AddFundScreenState();
}

class _AddFundScreenState extends State<AddFundScreen> {
  late final _amount = TextEditingController(
      text: '${(widget.initialAmount ?? 500).ceil().clamp(AddFundScreen.min.toInt(), AddFundScreen.max.toInt())}');
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final v = double.tryParse(_amount.text.trim());
    if (v == null || v < AddFundScreen.min || v > AddFundScreen.max) {
      setState(() => _error = 'Enter an amount between ₹10 and ₹50,000');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.currentBalance;
    return AccountScaffold(title: 'Add Fund', children: [
      AccountPanel(children: [
        Text('Current balance: ₹${b.toStringAsFixed(b % 1 == 0 ? 0 : 2)}', style: const TextStyle(fontSize: 13, color: AC.mute)),
        AccountField(
          label: 'Amount (₹)',
          hint: _error ?? 'Between ₹10 and ₹50,000 per top-up',
          child: TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: AC.input(hint: '500', prefix: '₹ '),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in [100, 500, 1000, 2000])
            AccountOption('₹$v', pill: true, selected: _amount.text == '$v', onTap: () => setState(() {
                  _amount.text = '$v';
                  _error = null;
                })),
        ]),
        AccountPrimaryButton('Add Fund', onPressed: _submit),
      ]),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text('Payments are processed securely by Razorpay. The amount is added to your wallet as soon as the payment succeeds.',
            style: TextStyle(fontSize: 12, color: AC.mute, height: 1.4)),
      ),
    ]);
  }
}
