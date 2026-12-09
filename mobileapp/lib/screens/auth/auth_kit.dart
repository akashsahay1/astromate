import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../config/config.dart';

/// Small pieces shared by the sign-in screens and the profile editors.

/// The sentence AuthService put in its `Exception(...)`; anything else (plugin, Dio, Firebase) shows [fallback], never raw text.
String errorText(Object e, [String fallback = 'Something went wrong. Please try again.']) {
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : fallback;
}

/// Full name: required, at least 2 characters.
String? nameProblem(String? v) {
  final n = (v ?? '').trim();
  return n.isEmpty ? 'Please enter your name' : n.length < 2 ? 'Name must be at least 2 characters' : null;
}

/// Indian mobile number typed after the +91 prefix. Empty passes unless [required].
String? phoneProblem(String? v, {bool required = true}) {
  final d = (v ?? '').trim();
  if (d.isEmpty) return required ? 'Please enter your mobile number' : null;
  return d.length == 10 ? null : 'Mobile number must be 10 digits';
}

/// Camera or gallery sheet; null when dismissed.
Future<ImageSource?> pickImageSource(BuildContext context, String title) => showAmSheet<ImageSource>(
      context,
      title: title,
      child: (c) => AmGroup(children: [
        AmRow(icon: Icons.photo_camera_outlined, title: 'Take a photo', onTap: () => Navigator.pop(c, ImageSource.camera)),
        AmRow(icon: Icons.photo_library_outlined, title: 'Choose from gallery', onTap: () => Navigator.pop(c, ImageSource.gallery)),
      ]),
    );

/// Mail to support; shows the address when there is no mail app.
Future<void> emailSupport(BuildContext context) async {
  final uri = Uri(scheme: 'mailto', path: Config.supportEmail, query: 'subject=Account Update Request');
  final opened = await launchUrl(uri).catchError((_) => false);
  if (!opened && context.mounted) showAmToast(context, 'Email: ${Config.supportEmail}');
}

/// Small-caps section label, same look as AmGroup's header.
Widget overline(String text) => Padding(
      padding: const EdgeInsets.only(left: 2, top: 20, bottom: 8),
      child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
    );

/// Bottom-sheet date wheel for a date of birth. Returns null when dismissed.
Future<DateTime?> showBirthDateSheet(BuildContext context, {DateTime? initial}) {
  final last = DateTime.now();
  var picked = initial ?? DateTime(last.year - 25, last.month, last.day);
  if (picked.isAfter(last)) picked = last;
  return showAmSheet<DateTime>(
    context,
    title: 'Date of birth',
    child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 200,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.date,
          initialDateTime: picked,
          minimumDate: DateTime(1900),
          maximumDate: last,
          onDateTimeChanged: (d) => picked = d,
        ),
      ),
      const SizedBox(height: 12),
      AmButton('Done', kind: AmButtonKind.dark, onPressed: () => Navigator.pop(ctx, DateTime(picked.year, picked.month, picked.day))),
    ]),
  );
}

/// Bottom-sheet time wheel (12-hour, AM/PM). Returns null when dismissed.
Future<TimeOfDay?> showBirthTimeSheet(BuildContext context, {TimeOfDay? initial}) {
  final i = initial ?? const TimeOfDay(hour: 12, minute: 0);
  var picked = DateTime(2000, 1, 1, i.hour, i.minute);
  return showAmSheet<TimeOfDay>(
    context,
    title: 'Time of birth',
    child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 200,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          use24hFormat: false,
          initialDateTime: picked,
          onDateTimeChanged: (d) => picked = d,
        ),
      ),
      const SizedBox(height: 12),
      AmButton('Done', kind: AmButtonKind.dark, onPressed: () => Navigator.pop(ctx, TimeOfDay(hour: picked.hour, minute: picked.minute))),
    ]),
  );
}

/// Six code boxes driven by one hidden field, so SMS/email autofill and paste fill the whole code.
/// The parent rebuilds on [onChanged] (the boxes read [controller]).
class OtpBoxes extends StatelessWidget {
  static const length = 6; // Firebase SMS code and the server's email code (lib/otp.ts OTP_LENGTH)
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  const OtpBoxes({super.key, required this.controller, required this.onChanged, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final code = controller.text;
    return Stack(alignment: Alignment.center, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Container(
            width: 46,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i == code.length ? B.surface : B.fill,
              borderRadius: BorderRadius.circular(12),
              border: i == code.length ? Border.all(color: B.ink, width: 1.5) : null,
            ),
            child: Text(i < code.length ? code[i] : '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink)),
          ),
        ],
      ]),
      Positioned.fill(
        child: Opacity(
          opacity: 0,
          child: TextField(
            controller: controller,
            autofocus: true,
            showCursor: false,
            enabled: enabled,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
            decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
            onChanged: onChanged,
          ),
        ),
      ),
    ]);
  }
}

/// Plain app bar: back arrow only, on the page background.
PreferredSizeWidget authAppBar() => AppBar(
      backgroundColor: B.bg,
      foregroundColor: B.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    );

/// Big page title with a muted line under it.
class AuthHeader extends StatelessWidget {
  final String title;
  final Widget? subtitle;
  const AuthHeader(this.title, {super.key, this.subtitle});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: B.ink)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          DefaultTextStyle.merge(style: const TextStyle(fontSize: 14, color: B.mute, height: 1.45), child: subtitle!),
        ],
      ]);
}

/// "—— or ——"
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) => const Row(children: [
        Expanded(child: Divider(color: B.line, height: 1)),
        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: TextStyle(fontSize: 12, color: B.mute))),
        Expanded(child: Divider(color: B.line, height: 1)),
      ]);
}

/// Red error line (used under buttons / code boxes).
class AuthError extends StatelessWidget {
  final String? text;
  const AuthError(this.text, {super.key});
  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: B.red, fontSize: 13, fontWeight: FontWeight.w500)),
        );
}

/// Public username for astrologers and pandits: '@' prefix, max 15, checked live against the API.
/// Same rule as the profile editor and the server: starts with a letter; letters, numbers, dot, underscore; no trailing or double dot/underscore.
class UsernameField extends StatefulWidget {
  final TextEditingController controller;

  /// When given, the username follows the full name ("Hena Devi" → "HenaDevi") until the user edits it.
  final TextEditingController? nameController;
  final bool enabled;
  const UsernameField({super.key, required this.controller, this.nameController, this.enabled = true});

  static String? problem(String v) {
    if (v.isEmpty) return 'Choose a username';
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9._]{2,14}$').hasMatch(v) || RegExp(r'[._]{2}|[._]$').hasMatch(v)) {
      return '3–15 letters, numbers, dot or underscore; start with a letter';
    }
    return null;
  }

  static String suggest(String fullName) {
    final s = fullName
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^A-Za-z0-9]'), ''))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join()
        .replaceFirst(RegExp(r'^[0-9]+'), '');
    return s.length > 15 ? s.substring(0, 15) : s;
  }

  @override
  State<UsernameField> createState() => UsernameFieldState();
}

class UsernameFieldState extends State<UsernameField> {
  final _form = GlobalKey<FormState>();
  Timer? _debounce;
  bool _edited = false;
  String _checked = ''; // the value the last server answer is about
  bool? _available;
  String? _reason;
  bool _submitted = false; // empty field only complains after a submit

  /// Runs the rule check (and the last server answer). Call from the screen's submit.
  bool validate() {
    _submitted = true;
    return _form.currentState?.validate() ?? true;
  }

  @override
  void initState() {
    super.initState();
    _edited = widget.controller.text.isNotEmpty;
    widget.nameController?.addListener(_followName);
    if (widget.controller.text.isNotEmpty) _schedule(widget.controller.text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.nameController?.removeListener(_followName);
    super.dispose();
  }

  void _followName() {
    if (_edited) return;
    final s = UsernameField.suggest(widget.nameController!.text);
    if (s == widget.controller.text) return;
    widget.controller.text = s;
    _schedule(s);
    setState(() {});
  }

  void _schedule(String v) {
    _debounce?.cancel();
    final u = v.trim();
    if (UsernameField.problem(u) != null) return;
    _debounce = Timer(const Duration(milliseconds: 500), () => _check(u));
  }

  Future<void> _check(String u) async {
    try {
      final base = await Config.baseUrl;
      final r = await http
          .get(Uri.parse('$base/public/username-available').replace(queryParameters: {'username': u}))
          .timeout(const Duration(seconds: 8));
      final j = jsonDecode(r.body);
      if (!mounted || widget.controller.text.trim() != u || j is! Map || j['available'] is! bool) return;
      setState(() {
        _checked = u;
        _available = j['available'] as bool;
        _reason = j['reason']?.toString();
      });
    } catch (_) {
      // ponytail: network/endpoint trouble never blocks sign-up; the server re-checks on save
    }
  }

  String? _validate(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty && !_submitted) return null;
    final p = UsernameField.problem(v);
    if (p != null) return p;
    if (v == _checked && _available == false) return _reason ?? 'That username is already taken';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.controller.text.trim();
    final ok = v.isNotEmpty && v == _checked && _available == true;
    return Form(
      key: _form,
      autovalidateMode: AutovalidateMode.always,
      child: AmField(
        label: 'Username',
        controller: widget.controller,
        enabled: widget.enabled,
        hint: 'yourname',
        maxLength: 15,
        autofillHints: const [AutofillHints.username],
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9._]'))],
        prefix: const Text('@', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: B.mute)),
        suffix: ok ? const AmBadge('✓ Available', tone: AmTone.success) : null,
        helper: 'Shown to customers instead of your name · ${v.length}/15 characters',
        validator: _validate,
        onChanged: (s) {
          _edited = true;
          setState(() {});
          _schedule(s);
        },
      ),
    );
  }
}

/// Sticky bottom action that rides above the keyboard (use as Scaffold.bottomNavigationBar).
Widget keyboardDock(BuildContext context, List<Widget> children) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AmDock(children: children),
    );
