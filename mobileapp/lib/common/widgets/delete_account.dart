import 'package:flutter/material.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// "Delete account" flow (App Store 5.1.1(v)): explain, require typing DELETE, call the API, go to login.
Future<void> confirmAndDeleteAccount(BuildContext context) async {
  final typed = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) => AlertDialog(
        title: const Text('Delete your account?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
            'This permanently removes your profile, birth details, saved addresses, cart and login. '
            'Any wallet balance is lost. Past orders and payments are kept without your personal details, as required for tax records. '
            'This cannot be undone.',
          ),
          const SizedBox(height: 12),
          const Text('Type DELETE to confirm', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: typed,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, hintText: 'DELETE'),
            onChanged: (_) => setD(() {}),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: typed.text.trim().toUpperCase() == 'DELETE' ? () => Navigator.pop(c, true) : null,
            child: const Text('Delete account', style: TextStyle(color: Color(0xFFB3261E))),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  try {
    await getIt<AuthService>().deleteAccount();
    messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
    nav.pushNamedAndRemoveUntil('/onboarding', (r) => false);
  } catch (e) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not delete your account. Please try again or contact support.')));
  }
}
