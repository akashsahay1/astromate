import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../models/user.dart' as app_user;
import '../support/help.dart';

/// Customer account tab: avatar header, settings as grouped rows, log out at the bottom.
class CustomerProfileView extends StatelessWidget {
  final app_user.User? user;
  final double walletBalance;
  final VoidCallback onAddFund, onEditProfile, onOrders, onHistory, onBookings, onLogout, onDeleteAccount;

  const CustomerProfileView({
    super.key,
    required this.user,
    required this.walletBalance,
    required this.onAddFund,
    required this.onEditProfile,
    required this.onOrders,
    required this.onHistory,
    required this.onBookings,
    required this.onLogout,
    required this.onDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    final u = user;
    final photo = u?.profilePicture;
    final female = (u?.gender ?? '').toLowerCase().startsWith('f');
    final phone = (u?.phone ?? '').isEmpty ? null : '${u?.countryCode ?? '+91'} ${u!.phone}';
    final contact = [phone ?? u?.email, u?.displayId].where((s) => s != null && s.isNotEmpty).join(' · ');
    final birth = [
      if (u?.dateOfBirth != null) DateFormat('d MMM y').format(u!.dateOfBirth!),
      if ((u?.placeOfBirth ?? '').isNotEmpty) u!.placeOfBirth!.split(',').first,
    ].join(' · ');
    final money = '₹${walletBalance.toStringAsFixed(walletBalance % 1 == 0 ? 0 : 2)}';

    return ColoredBox(
      color: B.bg,
      child: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          InkWell(
            onTap: onEditProfile,
            borderRadius: BorderRadius.circular(B.rCard),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: B.yellow100,
                  backgroundImage: photo != null && photo.isNotEmpty ? NetworkImage(photo) : null,
                  child: photo != null && photo.isNotEmpty ? null : ClipOval(child: DesignImage(female ? 'female' : 'male', width: 64, height: 64)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u?.name ?? 'Your profile', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: B.ink)),
                    if (contact.isNotEmpty) Text(contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute)),
                  ]),
                ),
                const Icon(Icons.edit_outlined, size: 20, color: B.faint, semanticLabel: 'Edit profile'),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          AmGroup(children: [
            AmRow(icon: Icons.account_balance_wallet_outlined, iconTone: AmTone.warn, title: 'Wallet', value: money, onTap: onAddFund),
            AmRow(icon: Icons.calendar_today_outlined, iconTone: AmTone.warn, title: 'Birth details', subtitle: birth.isEmpty ? 'Add for better readings' : birth, onTap: onEditProfile),
            AmRow(icon: Icons.event_note_outlined, iconTone: AmTone.danger, title: 'My bookings', onTap: onBookings),
            AmRow(icon: Icons.shopping_bag_outlined, title: 'My orders', onTap: onOrders),
            AmRow(icon: Icons.schedule, title: 'Consultation history', onTap: onHistory),
          ]),
          const SizedBox(height: 16),
          AmGroup(children: [
            AmRow(icon: Icons.help_outline, title: 'Help & support', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen()))),
            AmRow(icon: Icons.logout, iconTone: AmTone.danger, title: 'Log out', trailing: const SizedBox.shrink(), onTap: onLogout),
          ]),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: onDeleteAccount,
              child: const Text('Delete account', style: TextStyle(color: B.mute, fontSize: 13, decoration: TextDecoration.underline)),
            ),
          ),
        ]),
      ),
    );
  }
}
