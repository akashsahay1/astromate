import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../models/address.dart';
import '../../models/booking.dart';
import '../../services/api/addresses_api_service.dart';
import '../../services/api/bookings_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../services/wallet/wallet_service.dart';
import '../wallet/wallet.dart';
import 'my_bookings.dart';

String rupees(double v) => '₹${NumberFormat.decimalPattern('en_IN').format(v % 1 == 0 ? v.toInt() : v)}';

/// Round white back button + title.
class BookingsTopBar extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final bool back;
  const BookingsTopBar(this.title, {super.key, this.trailing, this.back = true});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    child: Row(
      children: [
        if (back) ...[
          Container(
            decoration: BoxDecoration(color: B.surface, shape: BoxShape.circle, boxShadow: B.sh1),
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.maybePop(context),
                child: const SizedBox(width: 36, height: 36, child: Icon(Icons.chevron_left, color: B.ink, semanticLabel: 'Back')),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ] else
          const SizedBox(width: 4),
        Expanded(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: B.ink)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Network image with the design's placeholder art when missing or failing.
class ServiceImage extends StatelessWidget {
  final PujaService s;
  final double? height;
  const ServiceImage(this.s, {super.key, this.height});

  @override
  Widget build(BuildContext context) {
    final fallback = DesignImage(
      switch (s.type) {
        'mantra' => 'ved-mantra-jaap',
        'consultation' => 'price-plan',
        _ => 'pooja',
      },
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
    );
    final url = s.imageUrl;
    if (url == null) return fallback;
    return Image.network(url, height: height, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback);
  }
}

class PriceLine extends StatelessWidget {
  final PujaService s;
  final double size;
  const PriceLine(this.s, {super.key, this.size = 18});

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: 8,
    children: [
      Text(
        rupees(s.price),
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: B.red),
      ),
      if (s.hasDiscount)
        Text(
          rupees(s.originalPrice),
          style: TextStyle(fontSize: size * 0.72, color: B.faint, decoration: TextDecoration.lineThrough),
        ),
    ],
  );
}

/// Puja / Ved Mantra catalogue (tabs), from the same lists the website sells.
/// initialType 'consultation' shows only the Mool Yojana price plans (no tabs).
class PujaServicesScreen extends StatefulWidget {
  final String initialType; // 'puja' | 'mantra' | 'consultation'
  const PujaServicesScreen({super.key, this.initialType = 'puja'});

  @override
  State<PujaServicesScreen> createState() => _PujaServicesScreenState();
}

class _PujaServicesScreenState extends State<PujaServicesScreen> {
  late String _type = widget.initialType;
  final Map<String, Future<List<PujaService>>> _lists = {};

  Future<List<PujaService>> _load(String type, {bool force = false}) =>
      force || !_lists.containsKey(type) ? (_lists[type] = BookingsApi.services(type)) : _lists[type]!;

  @override
  Widget build(BuildContext context) {
    final plans = widget.initialType == 'consultation';
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        child: Column(
          children: [
            BookingsTopBar(
              plans ? 'Price plans' : 'Puja & mantra',
              trailing: TextButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen())),
                icon: const Icon(Icons.event_note, size: 18, color: B.red),
                label: const Text('My bookings', style: TextStyle(color: B.red, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ),
            if (!plans)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: AmSegmented<String>(
                  options: const [('puja', 'पूजा'), ('mantra', 'मंत्र जाप')],
                  value: _type,
                  onChanged: (v) => setState(() => _type = v),
                ),
              ),
            Expanded(
              child: FutureBuilder<List<PujaService>>(
                key: ValueKey(_type),
                future: _load(_type),
                builder: (context, snap) {
                  Future<void> refresh() async {
                    setState(() => _load(_type, force: true));
                    await _lists[_type];
                  }

                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator(color: B.red));
                  }
                  if (snap.hasError) {
                    return BookingsMessage(
                      icon: Icons.wifi_off,
                      text: snap.error.toString().replaceFirst('Exception: ', ''),
                      action: 'Try again',
                      onAction: refresh,
                    );
                  }
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return BookingsMessage(
                      icon: Icons.self_improvement,
                      text: switch (_type) {
                        'mantra' => 'No mantra jaap services are available right now.',
                        'consultation' => 'No price plans are available right now.',
                        _ => 'No pujas are available right now.',
                      },
                      action: 'Refresh',
                      onAction: refresh,
                    );
                  }
                  return RefreshIndicator(
                    color: B.red,
                    onRefresh: refresh,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _ServiceCard(list[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final PujaService s;
  const _ServiceCard(this.s);

  void _open(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => PujaDetailScreen(service: s)));

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${s.nameEn}, ${rupees(s.price)}',
      child: Material(
        color: B.surface,
        borderRadius: BorderRadius.circular(B.rCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(B.rCard),
          onTap: () => _open(context),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
            child: Row(
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(color: B.yellow50, borderRadius: BorderRadius.circular(14)),
                  clipBehavior: Clip.antiAlias,
                  child: ServiceImage(s, height: 66),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(child: Text(s.nameEn, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink))),
                        if (s.tagEn != null) ...[const SizedBox(width: 6), AmBadge(s.tagEn!, tone: AmTone.warn)],
                      ]),
                      if (s.detailLine != null)
                        Text(s.detailLine!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: B.mute))
                      else if (s.nameHi.isNotEmpty && s.nameHi != s.nameEn)
                        Text(s.nameHi, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: B.mute)),
                      const SizedBox(height: 4),
                      PriceLine(s, size: 14),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: B.faint, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Centered icon + text + one action (empty and error states).
class BookingsMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onAction;
  const BookingsMessage({super.key, required this.icon, required this.text, required this.action, required this.onAction});

  @override
  Widget build(BuildContext context) => ListView(
    // scrollable so pull-to-refresh parents still work
    padding: const EdgeInsets.all(16),
    children: [
      const SizedBox(height: 24),
      AmEmpty(
        icon: icon,
        title: text,
        action: AmButton(action, kind: AmButtonKind.outline, small: true, expand: false, onPressed: onAction),
      ),
    ],
  );
}

class PujaDetailScreen extends StatelessWidget {
  final PujaService service;
  const PujaDetailScreen({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final s = service;
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            BookingsTopBar(s.nameEn),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Container(
                    height: 210,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const RadialGradient(colors: [Color(0xFFFFE9A8), B.yellow50], radius: 0.7),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ServiceImage(s, height: 210),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.nameEn,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink),
                  ),
                  if (s.nameHi.isNotEmpty && s.nameHi != s.nameEn) Text(s.nameHi, style: const TextStyle(fontSize: 15, color: B.mute)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (s.tagEn != null) _chip(Icons.local_florist_outlined, s.tagEn!),
                      if (s.subtitleEn != null) _chip(Icons.wb_sunny_outlined, s.subtitleEn!),
                      if (s.detailLine != null) _chip(s.type == 'mantra' ? Icons.repeat : Icons.schedule, s.detailLine!),
                      if (s.rating != null && s.rating! > 0) _chip(Icons.star_rounded, s.rating!.toStringAsFixed(1)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PriceLine(s, size: 24),
                  if (s.descriptionEn != null || s.descriptionHi != null) ...[
                    const SizedBox(height: 18),
                    const Text('About', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                    const SizedBox(height: 6),
                    if (s.descriptionEn != null) Text(s.descriptionEn!, style: const TextStyle(fontSize: 14, height: 1.5, color: B.ink2)),
                    if (s.descriptionHi != null) ...[
                      const SizedBox(height: 8),
                      Text(s.descriptionHi!, style: const TextStyle(fontSize: 14, height: 1.5, color: B.mute)),
                    ],
                  ],
                  const SizedBox(height: 18),
                  AmNote(
                    '',
                    child: Text(
                      s.type == 'consultation'
                          ? 'Pick a date and time. We assign a verified astrologer, who confirms before the session. '
                                'Paid from your wallet; cancel before the astrologer confirms for a full refund to your wallet.'
                          : 'Pick a date, time and address. We assign a verified pandit, who confirms before the day. '
                                'Paid from your wallet; cancel before the pandit confirms for a full refund to your wallet.',
                      style: const TextStyle(fontSize: 13, height: 1.4, color: B.warnInk),
                    ),
                  ),
                ],
              ),
            ),
            AmDock(children: [
              AmButton('Book now · ${rupees(s.price)}', icon: const Icon(Icons.event_available), onPressed: () => showBookingSheet(context, s)),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: B.ink2),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: B.ink),
          ),
        ),
      ],
    ),
  );
}

/// Book now: schedule, address, notes, price summary, pay from wallet. Opens My bookings on success.
Future<void> showBookingSheet(BuildContext context, PujaService s) async {
  final booked = await showModalBottomSheet<Booking>(
    context: context,
    isScrollControlled: true,
    backgroundColor: B.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(B.rSheet))),
    builder: (_) => _BookingSheet(s),
  );
  if (booked == null || !context.mounted) return;
  await showAmResult(
    context,
    success: true,
    title: 'Booking confirmed',
    amount: rupees(booked.amount),
    message: '${booked.bookingId} · ${booked.serviceName}\n${DateFormat('EEE d MMM, h:mm a').format(booked.scheduledAt)}\n'
        'Paid from your wallet. We will assign ${booked.type == 'consultation' ? 'an astrologer' : 'a pandit'} shortly.',
    button: 'View my bookings',
  );
  if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen()));
}

class _BookingSheet extends StatefulWidget {
  final PujaService s;
  const _BookingSheet(this.s);

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  late final _needsAddress = widget.s.type != 'consultation'; // plans are consultations, nothing to visit
  final _wallet = getIt<WalletService>();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _date;
  TimeOfDay? _time;
  List<Address> _saved = [];
  double? _balance;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBalance();
    if (_needsAddress) _loadAddresses();
  }

  @override
  void dispose() {
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadBalance() async {
    await _wallet.loadWalletBalance();
    if (mounted) setState(() => _balance = _wallet.currentBalance);
  }

  Future<void> _loadAddresses() async {
    final u = getIt<AuthService>().currentUser;
    if (u == null) return;
    final r = await getIt<AddressesApiService>().getAddresses(u.id);
    final list = r['addresses'] is List<Address> ? r['addresses'] as List<Address> : <Address>[];
    if (!mounted) return;
    setState(() {
      _saved = list;
      if (_address.text.isEmpty && list.isNotEmpty) {
        _address.text = (list.where((a) => a.isDefault).firstOrNull ?? list.first).fullAddress;
      } else if (_address.text.isEmpty && (u.address ?? '').isNotEmpty) {
        _address.text = [u.address, u.city, u.state].whereType<String>().where((x) => x.isNotEmpty).join(', ');
      }
    });
  }

  DateTime? get _when => _date == null || _time == null ? null : DateTime(_date!.year, _date!.month, _date!.day, _time!.hour, _time!.minute);

  // ponytail: 2h lead time so the admin can assign a pandit; make it a server setting if ops wants another value
  static const _lead = Duration(hours: 2);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
      helpText: _needsAddress ? 'Choose the puja date' : 'Choose the consultation date',
    );
    if (d != null) {
      setState(() {
        _date = d;
        _error = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0), helpText: 'Choose the start time');
    if (t != null) {
      setState(() {
        _time = t;
        _error = null;
      });
    }
  }

  Future<void> _topUp(double shortfall) async {
    // AddFund minimum is ₹10; round up to whole rupees
    await Navigator.push(context, MaterialPageRoute(builder: (_) => WalletScreen(topUpAmount: shortfall.ceilToDouble().clamp(10, 50000))));
    if (mounted) await _loadBalance(); // back from the wallet: the button turns into Pay if it is enough now
  }

  Future<void> _submit() async {
    final when = _when;
    final problem = when == null
        ? 'Choose a date and time'
        : when.isBefore(DateTime.now().add(_lead))
        ? 'Choose a time at least 2 hours from now'
        : _needsAddress && _address.text.trim().length < 8
        ? 'Enter the full address where the puja will be done'
        : null;
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    try {
      final b = await BookingsApi.bookAndPay(
        service: widget.s,
        scheduledAt: when!,
        address: _needsAddress ? _address.text.trim() : null,
        notes: _notes.text.trim(),
      );
      _wallet.loadWalletBalance(); // keep the cached balance fresh for other screens
      if (mounted) Navigator.pop(context, b);
    } on InsufficientBalance catch (e) {
      setState(() {
        _balance = e.available;
        _error = e.toString();
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final balance = _balance;
    final short = balance == null ? 0.0 : (s.price - balance);
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: B.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            Text('Book ${s.nameEn}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _pickerBox('Date', Icons.calendar_today_outlined, _date == null ? null : DateFormat('EEE, d MMM').format(_date!), _pickDate)),
                const SizedBox(width: 10),
                Expanded(child: _pickerBox('Time', Icons.schedule, _time?.format(context), _pickTime)),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(left: 2, top: 6),
              child: Text('At least 2 hours from now', style: TextStyle(fontSize: 12, color: B.mute)),
            ),
            if (_needsAddress) ...[
              const SizedBox(height: 14),
              if (_saved.isNotEmpty) ...[
                AmChips(
                  options: [for (final a in _saved.take(4)) '${a.addressTypeDisplayName} · ${a.city}'],
                  selected: {for (final a in _saved.take(4)) if (_address.text == a.fullAddress) '${a.addressTypeDisplayName} · ${a.city}'},
                  onToggle: (label) => setState(() {
                    _address.text = _saved.take(4).firstWhere((a) => '${a.addressTypeDisplayName} · ${a.city}' == label).fullAddress;
                  }),
                ),
                const SizedBox(height: 10),
              ],
              GooglePlacesAddressField(
                addressController: _address,
                label: 'Address',
                hint: 'House, street, area, city',
                maxLines: 2,
                onAddressSelected: () => setState(() {}),
              ),
            ],
            const SizedBox(height: 14),
            AmField(
              label: _needsAddress ? 'Notes for the pandit (optional)' : 'Your questions for the astrologer (optional)',
              controller: _notes,
              maxLines: 3,
              maxLength: 500,
              hint: _needsAddress ? 'Family names, gotra, special requests…' : 'What would you like guidance on?',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
              child: Column(
                children: [
                  _row(s.nameEn, rupees(s.price)),
                  if (s.hasDiscount) ...[const SizedBox(height: 8), _row('You save', '− ${rupees(s.originalPrice - s.price)}', color: B.success)],
                  const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1, color: B.line)),
                  _row('Total', rupees(s.price), bold: true),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (balance != null && short > 0)
              AmNote('Wallet ${rupees(balance)} · you need ${rupees(short.ceilToDouble())} more', tone: AmTone.danger, icon: Icons.account_balance_wallet_outlined)
            else
              AmNote('Wallet ${balance == null ? '…' : rupees(balance)}', tone: AmTone.neutral, icon: Icons.account_balance_wallet_outlined),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: B.red, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 14),
            if (balance != null && short > 0)
              AmButton(
                'Add ${rupees(short.ceilToDouble())} to wallet',
                kind: AmButtonKind.cta,
                icon: const Icon(Icons.account_balance_wallet_outlined),
                onPressed: _busy ? null : () => _topUp(short),
              )
            else
              AmButton('Pay ${rupees(s.price)} from wallet', icon: const Icon(Icons.lock_outline), loading: _busy, onPressed: balance == null ? null : _submit),
          ],
        ),
      ),
    );
  }

  Widget _pickerBox(String label, IconData icon, String? text, VoidCallback onTap) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
      ),
      Material(
        color: B.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(B.rField), side: const BorderSide(color: B.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(B.rField),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(text ?? 'Select', style: TextStyle(fontSize: 15, fontWeight: text == null ? FontWeight.w400 : FontWeight.w500, color: text == null ? B.faint : B.ink)),
                ),
                Icon(icon, size: 18, color: B.faint),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _row(String a, String b, {bool bold = false, Color? color}) => Row(
    children: [
      Expanded(
        child: Text(
          a,
          style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400, color: bold ? B.ink : B.mute),
        ),
      ),
      Text(
        b,
        style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color ?? B.ink),
      ),
    ],
  );
}
