import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../models/user.dart' show User;

/// Help & support: common answers first, then ways to reach us (email shown as text with a copy button).
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  static const _email = 'support@astromate.online';
  static const _phone = '+91 9507000066';

  // Each role gets its own answers: customers pay for help, experts and sellers earn and get reviewed.
  static const _customerCommon = [
    (
      AmTopic.wallet,
      'Money was deducted but not added',
      'If a payment failed after money left your account, it is refunded automatically by your bank in 3 to 5 working days.\n\n'
          'If the payment went through but your wallet balance did not change, pull down on the wallet screen to refresh, or log out and back in. '
          'Still missing? Write to us with the payment time and amount.',
    ),
    (
      AmTopic.call,
      'My call dropped',
      'You are only charged for the minutes you were connected. Check your internet connection and microphone permission, then try again.\n\n'
          'If the astrologer did not answer, they may be busy. Any amount held for an unanswered request goes back to your wallet.',
    ),
    (
      AmTopic.bookings,
      'My pandit is late or did not come',
      'Open My bookings and call the pandit from the booking. If they have not started 15 minutes after the booking time, tap Report a problem. '
          'Our team checks it, and if the pandit did not come, the full amount goes back to your wallet.',
    ),
    (
      AmTopic.orders,
      'Where is my order?',
      'Open Profile, then My orders, to see the status of each order. Once the seller ships it, the courier and tracking number appear there.',
    ),
  ];

  static const _customerFaqs = [
    ('How do I start a consultation?',
        'Browse our astrologers, pick one that suits you and tap Call or Chat. Make sure your wallet has enough balance for the consultation.'),
    ('How do I add money to my wallet?',
        'Open Wallet from the bottom bar, tap Add money and choose an amount or enter your own. You can pay with any of the available methods.'),
    ('Can I get a refund if I\'m not satisfied?',
        'Contact our support team within 24 hours of the consultation and we will review your case for a possible refund.'),
    ('How are consultation charges calculated?',
        'Charges are per minute at the astrologer\'s rate. The timer starts when the astrologer accepts and stops when either of you ends the session.'),
    ('Can I read an old chat again?',
        'Yes. Open History and tap View chat. Chats are kept for 30 days.'),
    ('Is my personal information safe?',
        'Yes. Consultations are confidential, your information is stored securely and we never share your data with third parties.'),
  ];

  static const _astrologerCommon = [
    (
      AmTopic.call,
      'Calls are not reaching me',
      'Keep the switch on Home set to Online only while you can take calls. Allow notifications for Astromate, and on Android allow '
          '"Display over other apps" and full-screen alerts, and turn off battery saving for the app. Then calls ring even when the phone is locked.',
    ),
    (
      AmTopic.wallet,
      'When do I get paid?',
      'Your earnings from each session collect in your Wallet. Our team pays them to the bank account in Bank & PAN, and you get a notification when a payment is made. '
          'Make sure your bank details and PAN are correct.',
    ),
    (
      AmTopic.wallet,
      'How do I change my rates?',
      'After approval your rates are locked. Open Profile, then Edit profile, then Consultation rates, and tap Request rate change. '
          'Our team reviews the new rates and you are notified when they are approved.',
    ),
    (
      AmTopic.chat,
      'I cannot edit some of my details',
      'Name, email, bank, PAN, languages, skills and certificates are locked once you are approved, so customers see verified details. '
          'Write to us below with what you want to change.',
    ),
  ];

  static const _astrologerFaqs = [
    ('How are my earnings worked out?',
        'You earn for the minutes a customer was connected, at your per-minute rate. Each session and what it earned shows in Consultations.'),
    ('What if I miss a call or chat request?',
        'The customer is not charged and the request ends after 2 minutes. Go Offline when you are away so customers are not kept waiting.'),
    ('How do customers find me?',
        'Customers see approved astrologers in the Call and Chat lists, with online ones first. A complete profile with a clear photo, a good bio and certificates helps.'),
    ('Where do I see my reviews?',
        'Customers can rate you after a session. You get a notification for each new review, and your rating shows on your profile.'),
    ('Can I take bookings for consultations?',
        'Yes. When our team assigns you a booked consultation it appears under Assigned bookings. Accept it, and you are reminded before the time.'),
  ];

  static const _panditCommon = [
    (
      AmTopic.bookings,
      'I got a new booking',
      'Open Bookings and accept or decline it. You are reminded every 5 minutes until you answer; after 15 minutes our team is told so the customer is not left waiting.',
    ),
    (
      AmTopic.call,
      'Where is the customer\'s phone number?',
      'The customer\'s phone number shows on the booking once you accept it. Before that it stays hidden.',
    ),
    (
      AmTopic.bookings,
      'I am running late',
      'Call the customer from the booking straight away. If you have not started 15 minutes after the booking time, the customer can report it, '
          'and if you did not come they are refunded.',
    ),
    (
      AmTopic.wallet,
      'When do I get paid?',
      'After you mark a booking completed, our team pays your share to the bank account in your profile and you get a notification.',
    ),
  ];

  static const _panditFaqs = [
    ('How do I mark a puja as done?',
        'Open the booking under Bookings and tap Start when you begin, then Mark completed when you finish.'),
    ('Can I decline a booking?',
        'Yes, tap Decline. The booking goes back to our team to assign another pandit.'),
    ('I cannot edit some of my details',
        'Name, email, bank and PAN are locked once you are approved. Write to us below with what you want to change.'),
  ];

  static const _sellerCommon = [
    (
      AmTopic.orders,
      'How do I ship an order?',
      'Open Orders, pick the order, mark it packed, then shipped with the courier name and tracking number. The customer is notified at each step.',
    ),
    (
      AmTopic.orders,
      'My product is not showing in the shop',
      'Every new or edited product is reviewed by our team first. You get a notification when it is approved or needs changes.',
    ),
    (
      AmTopic.orders,
      'A customer cancelled an order',
      'You get a notification. Do not ship it. If you already shipped it, write to us below with the order number.',
    ),
    (
      AmTopic.wallet,
      'When do I get paid?',
      'Payment for delivered orders is sent by our team to the bank account in your profile, and you get a notification when it is paid.',
    ),
  ];

  static const _sellerFaqs = [
    ('How do I change a price or stock?',
        'Open Products, tap the product and edit it. Price changes go to our team for review before they show in the shop.'),
    ('I cannot edit some of my details',
        'Business name, bank and PAN are locked once you are approved. Write to us below with what you want to change.'),
  ];

  static User? get _user => getIt<AuthService>().currentUser; // read each time: the role can change after logout
  static List<((IconData, AmTone), String, String)> get _common => _user?.isAstrologer == true
      ? _astrologerCommon
      : _user?.isPandit == true
          ? _panditCommon
          : _user?.isMerch == true
              ? _sellerCommon
              : _customerCommon;
  static List<(String, String)> get _faqs => _user?.isAstrologer == true
      ? _astrologerFaqs
      : _user?.isPandit == true
          ? _panditFaqs
          : _user?.isMerch == true
              ? _sellerFaqs
              : _customerFaqs;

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
    // launchUrl returns false (or throws on some platforms) when no app can open it
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) showAmToast(context, 'Could not open $what', tone: AmTone.danger);
  }

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(title: 'Help & support', children: [
      AmGroup(header: 'Common answers', children: [
        for (final ((icon, tone), title, body) in _common) AmRow(icon: icon, iconTone: tone, title: title, onTap: () => _openAnswer(title, body)),
      ]),
      AmGroup(header: 'More questions', children: [
        for (final (q, a) in _faqs) AmRow(title: q, onTap: () => _openAnswer(q, a)),
      ]),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: B.card(),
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
