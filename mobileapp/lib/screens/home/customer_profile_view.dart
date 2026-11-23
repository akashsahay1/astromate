import 'package:flutter/material.dart';
import '../../common/design/astro_design.dart';
import '../../models/user.dart' as app_user;

/// Customer account tab in the client design (Lovable routes/profile.tsx):
/// full-bleed photo on black, white bottom card with stats, Add Fund / Edit Profile, Logout.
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

  static const _ink = Color(0xFF111111);
  static const _mute = Color(0xFF6B6B70);
  static const _line = Color(0xFFE6E6E8);
  static const _ghost = Color(0xFFF1F1F3);
  static const _danger = Color(0xFFB3261E);
  static const _dangerLine = Color(0xFFEFC9C6);

  @override
  Widget build(BuildContext context) {
    final u = user;
    final photo = u?.profilePicture;
    final female = (u?.gender ?? '').toLowerCase().startsWith('f');
    final h = MediaQuery.of(context).size.height;
    return ColoredBox(
      color: _ink,
      child: Stack(children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: h * 0.5,
          child: photo != null && photo.isNotEmpty
              ? Image.network(photo, fit: BoxFit.cover, alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => DesignImage(female ? 'female' : 'male', fit: BoxFit.cover))
              : ColoredBox(color: const Color(0xFF2A2A2E), child: DesignImage(female ? 'female' : 'male', fit: BoxFit.contain)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: h * 0.42),
            padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
            decoration: const BoxDecoration(color: AD.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(u?.name ?? 'Your profile', textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: _ink)),
              if ((u?.placeOfBirth ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(u!.placeOfBirth!, style: const TextStyle(fontSize: 14, color: _mute)),
              ],
              const SizedBox(height: 22),
              Container(
                decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: _line))),
                child: Row(children: [
                  _stat('₹${walletBalance.toStringAsFixed(walletBalance % 1 == 0 ? 0 : 2)}', 'Fund', onAddFund),
                  _stat('Orders', 'Shop orders', onOrders),
                  _stat('History', 'Consultations', onHistory),
                ]),
              ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: _button('Add Fund', _ink, AD.white, onAddFund)),
                const SizedBox(width: 10),
                Expanded(child: _button('Edit Profile', _ghost, _ink, onEditProfile)),
              ]),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: _button('My Puja Bookings', _ghost, _ink, onBookings)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton(
                  onPressed: onLogout,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _danger,
                    side: const BorderSide(color: _dangerLine),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Logout', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              TextButton(
                onPressed: onDeleteAccount,
                child: const Text('Delete account', style: TextStyle(color: _mute, fontSize: 13, decoration: TextDecoration.underline)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stat(String value, String label, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12, color: _mute)),
            ]),
          ),
        ),
      );

  Widget _button(String label, Color bg, Color fg, VoidCallback onTap) => SizedBox(
        height: 46,
        child: ElevatedButton(
          onPressed: onTap,
          style: ElevatedButton.styleFrom(backgroundColor: bg, foregroundColor: fg, elevation: 0, shape: const StadiumBorder()),
          child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
      );
}
