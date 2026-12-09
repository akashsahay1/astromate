import 'package:material_ui/material_ui.dart';
import '../design/am_widgets.dart';
import '../design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// "Delete account" flow (App Store 5.1.1(v)): explain, require typing DELETE, call the API, go to login.
Future<void> confirmAndDeleteAccount(BuildContext context) async {
  final typed = TextEditingController();
  // ponytail: own Dialog (styled like showAmDialog) because the main button stays disabled until DELETE is typed.
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) => Dialog(
        backgroundColor: B.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: B.red50, shape: BoxShape.circle),
                child: const Icon(Icons.delete_forever_outlined, color: B.red, size: 28),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Delete your account?', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 6),
            const Text(
              'This removes your profile, birth details, addresses, cart and login for good. Any wallet balance is lost. '
              'Past orders and payments are kept without your personal details, for tax records. This cannot be undone.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: B.mute, height: 1.45),
            ),
            const SizedBox(height: 14),
            AmField(
              label: 'Type DELETE to confirm',
              controller: typed,
              hint: 'DELETE',
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setD(() {}),
            ),
            const SizedBox(height: 18),
            AmButton(
              'Delete account',
              kind: AmButtonKind.primary,
              onPressed: typed.text.trim().toUpperCase() == 'DELETE' ? () => Navigator.pop(c, true) : null,
            ),
            const SizedBox(height: 6),
            AmButton('Keep my account', kind: AmButtonKind.text, onPressed: () => Navigator.pop(c, false)),
          ]),
        ),
      ),
    ),
  );
  Future.delayed(const Duration(seconds: 1), typed.dispose); // after the dialog's exit animation, which still builds the field
  if (ok != true || !context.mounted) return;
  final nav = Navigator.of(context);
  try {
    await getIt<AuthService>().deleteAccount();
    if (context.mounted) showAmToast(context, 'Your account has been deleted.', tone: AmTone.success);
    nav.pushNamedAndRemoveUntil('/welcome', (r) => false);
  } catch (e) {
    if (context.mounted) showAmToast(context, 'Could not delete your account. Try again or contact support.', tone: AmTone.danger);
  }
}
