import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';

/// Help & support: common answers first, then ways to reach us (email shown as text with a copy button).
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  static const _email = 'support@astromate.online';
  static const _phone = '+91 9507000066';

  static const _common = [
    (
      Icons.account_balance_wallet_outlined,
      AmTone.warn,
      'Money was deducted but not added',
      'If a payment failed after money left your account, it is refunded automatically by your bank in 3 to 5 working days.\n\n'
          'If the payment went through but your wallet balance did not change, pull down on the wallet screen to refresh, or log out and back in. '
          'Still missing? Write to us with the payment time and amount.',
    ),
    (
      Icons.call_outlined,
      AmTone.danger,
      'My call dropped',
      'You are only charged for the minutes you were connected. Check your internet connection and microphone permission, then try again.\n\n'
          'If the astrologer did not answer, they may be busy. Any amount held for an unanswered request goes back to your wallet.',
    ),
    (
      Icons.shopping_bag_outlined,
      AmTone.neutral,
      'Where is my order?',
      'Open Profile, then My orders, to see the status of each order. Once the seller ships it, the courier and tracking number appear there.',
    ),
    (
      Icons.chat_bubble_outline,
      AmTone.neutral,
      'My chat messages are not sending',
      'Check your internet connection and reopen the chat. If the astrologer is not replying, they may be with another customer.',
    ),
  ];

  static const _faqs = [
    ('How do I start a consultation?',
        'Browse our astrologers, pick one that suits you and tap Call or Chat. Make sure your wallet has enough balance for the consultation.'),
    ('How do I add money to my wallet?',
        'Open Wallet from the bottom bar, tap Add money and choose an amount or enter your own. You can pay with any of the available methods.'),
    ('Can I get a refund if I\'m not satisfied?',
        'Contact our support team within 24 hours of the consultation and we will review your case for a possible refund.'),
    ('How are consultation charges calculated?',
        'Charges are per minute at the astrologer\'s rate. The timer starts when the astrologer accepts and stops when either of you ends the session.'),
    ('What if an astrologer doesn\'t respond?',
        'If an astrologer does not respond within 2 minutes, the request is cancelled automatically and any amount held is returned to your wallet.'),
    ('How can I rate an astrologer?',
        'After a consultation you are asked to rate the astrologer. You can also rate from your consultation history.'),
    ('Is my personal information safe?',
        'Yes. Consultations are confidential, your information is stored securely and we never share your data with third parties.'),
  ];

  void _openAnswer(String title, String body) => showAmSheet<void>(
        context,
        title: title,
        child: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(body, style: const TextStyle(fontSize: 14, color: B.ink2, height: 1.5)),
          const SizedBox(height: 16),
          AmButton('Got it', kind: AmButtonKind.outline, onPressed: () => Navigator.pop(ctx)),
        ]),
      );

  Future<void> _copyEmail() async {
    await Clipboard.setData(const ClipboardData(text: _email));
    if (!mounted) return;
    showAmToast(context, 'Email copied');
  }

  Future<void> _launch(Uri uri, String what) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (!mounted) return;
      showAmToast(context, 'Could not open $what', tone: AmTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(title: 'Help & support', children: [
      AmGroup(header: 'Common answers', children: [
        for (final (icon, tone, title, body) in _common) AmRow(icon: icon, iconTone: tone, title: title, onTap: () => _openAnswer(title, body)),
      ]),
      AmGroup(header: 'More questions', children: [
        for (final (q, a) in _faqs) AmRow(title: q, onTap: () => _openAnswer(q, a)),
      ]),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Still need help?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 2),
          const Text('Write to us and we reply within a day.', style: TextStyle(color: B.mute, fontSize: 13)),
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.only(left: 14, right: 4),
            decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rField), border: Border.all(color: B.line)),
            child: Row(children: [
              const Expanded(child: SelectableText(_email, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              IconButton(onPressed: _copyEmail, tooltip: 'Copy email', icon: const Icon(Icons.copy_rounded, size: 18, color: B.ink)),
            ]),
          ),
          const SizedBox(height: 10),
          AmButton('Write an email', kind: AmButtonKind.outline, icon: const Icon(Icons.mail_outline),
              onPressed: () => _launch(Uri.parse('mailto:$_email?subject=Support%20Request'), 'email')),
          const SizedBox(height: 8),
          AmButton('Call $_phone', kind: AmButtonKind.text, icon: const Icon(Icons.call_outlined),
              onPressed: () => _launch(Uri.parse('tel:${_phone.replaceAll(' ', '')}'), 'phone')),
          const Text('Phone: Mon to Sat, 9 am to 9 pm', textAlign: TextAlign.center, style: TextStyle(color: B.mute, fontSize: 12)),
        ]),
      ),
    ]);
  }
}
