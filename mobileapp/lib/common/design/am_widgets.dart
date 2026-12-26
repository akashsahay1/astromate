import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'brand.dart';

/// Astromate component kit (approved design system, 2026-11-28).
/// Fields have their label ABOVE a plain box; pickers open bottom sheets; buttons are full-width and equal height.

// ───────────────────────── Fields ─────────────────────────

/// Label above, plain white box with a thin border. Focus = dark border, error = red border + tint, locked = filled, read-only.
class AmField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final Widget? prefix;
  final Widget? suffix;
  final Widget? labelAction; // e.g. "Change" beside the label; still tappable when the field is locked
  final bool obscure;
  final bool locked;
  final bool enabled;
  final int maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool readOnly;
  final FocusNode? focusNode;
  final bool autofocus;

  const AmField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.prefix,
    this.suffix,
    this.labelAction,
    this.obscure = false,
    this.locked = false,
    this.enabled = true,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.autofillHints,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.readOnly = false,
    this.focusNode,
    this.autofocus = false,
  });

  static OutlineInputBorder _b(Color c, [double w = 1.5]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: BorderSide(color: c, width: w));

  @override
  Widget build(BuildContext context) {
    final off = locked || !enabled;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: EdgeInsets.only(left: 2, bottom: labelAction == null ? 6 : 0),
        child: Row(children: [
          Expanded(child: Text(label, style: B.label)),
          ?labelAction,
        ]),
      ),
      TextFormField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        obscureText: obscure,
        enabled: !off,
        readOnly: readOnly,
        onTap: onTap,
        maxLines: obscure ? 1 : maxLines,
        minLines: maxLines > 3 ? 3 : maxLines, // never above maxLines (Flutter asserts)
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        textCapitalization: textCapitalization,
        inputFormatters: inputFormatters,
        autofillHints: autofillHints,
        validator: validator,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: off ? B.mute : B.ink),
        cursorColor: B.red,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: off ? B.fill : B.surface,
          hintText: hint ?? 'Enter ${label.toLowerCase()}',
          hintStyle: const TextStyle(color: B.faint, fontWeight: FontWeight.w400),
          helperText: helper,
          helperMaxLines: 3,
          helperStyle: const TextStyle(fontSize: 12, color: B.mute),
          errorMaxLines: 3,
          errorStyle: const TextStyle(fontSize: 12, color: B.red, fontWeight: FontWeight.w500),
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          prefixIcon: prefix == null ? null : Padding(padding: const EdgeInsets.only(left: 12, right: 8), child: prefix),
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: locked
              ? const Padding(padding: EdgeInsets.only(right: 12), child: Icon(Icons.lock_outline, size: 18, color: B.faint))
              : suffix == null
                  ? null
                  : Padding(padding: const EdgeInsets.only(right: 8), child: suffix),
          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          border: _b(B.line, 1),
          enabledBorder: _b(B.line, 1),
          disabledBorder: _b(B.fill, 1),
          focusedBorder: _b(B.ink),
          errorBorder: _b(B.red),
          focusedErrorBorder: _b(B.red),
        ),
      ),
    ]);
  }
}

/// "+91" style text prefix for phone fields.
class AmPrefixText extends StatelessWidget {
  final String text;
  const AmPrefixText(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: B.ink));
}

/// A field-looking control that opens a bottom-sheet list (replaces dropdowns).
class AmSelect<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;
  final String? hint;
  final String? errorText;
  final bool locked;
  const AmSelect({super.key, required this.label, required this.value, required this.options, required this.labelOf, required this.onChanged, this.hint, this.errorText, this.locked = false});

  @override
  Widget build(BuildContext context) {
    final err = errorText != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text(label, style: B.label)),
      Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(B.rField),
          onTap: locked
              ? null
              : () async {
                  final picked = await showAmSheet<T>(
                    context,
                    title: label,
                    child: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final o in options)
                        ListTile(
                          title: Text(labelOf(o), style: TextStyle(fontWeight: o == value ? FontWeight.w600 : FontWeight.w400)),
                          trailing: o == value ? const Icon(Icons.check, color: B.red) : null,
                          onTap: () => Navigator.pop(ctx, o),
                        ),
                    ]),
                  );
                  if (picked != null) onChanged(picked);
                },
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: locked ? B.fill : (err ? B.red50 : B.surface),
              borderRadius: BorderRadius.circular(B.rField),
              border: Border.all(color: err ? B.red : B.line, width: err ? 1.5 : 1),
            ),
            child: Row(children: [
              Expanded(
                child: Text(value == null ? (hint ?? 'Select') : labelOf(value as T),
                    style: TextStyle(fontSize: 15, fontWeight: value == null ? FontWeight.w400 : FontWeight.w500, color: value == null ? B.faint : (locked ? B.mute : B.ink))),
              ),
              Icon(locked ? Icons.lock_outline : Icons.keyboard_arrow_down_rounded, size: locked ? 18 : 22, color: B.faint),
            ]),
          ),
        ),
      ),
      if (err) Padding(padding: const EdgeInsets.only(left: 2, top: 6), child: Text(errorText!, style: const TextStyle(fontSize: 12, color: B.red, fontWeight: FontWeight.w500))),
    ]);
  }
}

// ───────────────────────── Buttons ─────────────────────────

enum AmButtonKind { primary, cta, dark, outline, danger, text }

/// Full-width, 50px tall (38 when [small]); icon and text centred together.
class AmButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AmButtonKind kind;
  final Widget? icon;
  final bool loading;
  final bool small;
  final bool expand;
  const AmButton(this.label, {super.key, this.onPressed, this.kind = AmButtonKind.primary, this.icon, this.loading = false, this.small = false, this.expand = true});

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    final (Color bg, Color fg, BorderSide? side) = switch (kind) {
      AmButtonKind.primary => (B.red, Colors.white, null),
      AmButtonKind.cta => (B.yellow, B.ink, null),
      AmButtonKind.dark => (B.ink, Colors.white, null),
      AmButtonKind.outline => (B.surface, B.ink, const BorderSide(color: B.line, width: 1.5)),
      AmButtonKind.danger => (B.red50, B.red, null),
      AmButtonKind.text => (Colors.transparent, B.red, null),
    };
    final child = loading
        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[IconTheme(data: IconThemeData(color: fg, size: small ? 16 : 20), child: icon!), const SizedBox(width: 8)],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]);
    final btn = TextButton(
      onPressed: disabled ? null : () {
        HapticFeedback.lightImpact();
        onPressed!();
      },
      style: TextButton.styleFrom(
        backgroundColor: disabled && kind != AmButtonKind.text ? B.line : bg,
        foregroundColor: fg,
        disabledForegroundColor: kind == AmButtonKind.text ? B.faint : (loading ? fg : B.faint),
        minimumSize: Size(expand ? double.infinity : 0, small ? 38 : 50),
        // small buttons sit inside cards: no invisible extra tap margin, so card padding looks even
        tapTargetSize: small ? MaterialTapTargetSize.shrinkWrap : null,
        padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 11 : 14), side: side ?? BorderSide.none),
        textStyle: TextStyle(fontFamily: B.font, fontWeight: FontWeight.w600, fontSize: small ? 13 : 15),
      ),
      child: child,
    );
    return btn;
  }
}

/// Official Google "G" + Apple buttons. Apple shows on iOS (Sign in with Apple isn't set up for Android).
class AmSocialButtons extends StatelessWidget {
  final VoidCallback? onGoogle;
  final VoidCallback? onApple;
  final bool busy;
  const AmSocialButtons({super.key, this.onGoogle, this.onApple, this.busy = false});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        AmButton('Continue with Google', kind: AmButtonKind.outline, onPressed: busy ? null : onGoogle, icon: Image.asset('assets/images/google.png', width: 20, height: 20)),
        if (Platform.isIOS && onApple != null) ...[
          const SizedBox(height: 10),
          AmButton('Continue with Apple', kind: AmButtonKind.dark, onPressed: busy ? null : onApple, icon: const Icon(Icons.apple)),
        ],
      ]);
}

/// Sticky bottom action area (main action of a screen).
class AmDock extends StatelessWidget {
  final List<Widget> children;
  final bool white;
  const AmDock({super.key, required this.children, this.white = false});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: white ? B.surface : B.bg,
          border: white ? const Border(top: BorderSide(color: B.line)) : null,
        ),
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.of(context).padding.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

// ───────────────────────── Choices ─────────────────────────

class AmSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const AmSegmented({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final (v, l) in options)
            Expanded(
              child: Semantics(
                selected: v == value,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(color: v == value ? B.surface : Colors.transparent, borderRadius: BorderRadius.circular(9), boxShadow: v == value ? B.sh1 : null),
                    alignment: Alignment.center,
                    child: Text(l, style: TextStyle(fontSize: 13, fontWeight: v == value ? FontWeight.w600 : FontWeight.w500, color: v == value ? B.ink : B.mute)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// Multi- or single-select chips. Selected = near-black with a tick.
class AmChips extends StatelessWidget {
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  const AmChips({super.key, required this.options, required this.selected, required this.onToggle});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final o in options)
          Semantics(
            selected: selected.contains(o),
            button: true,
            child: GestureDetector(
              onTap: () => onToggle(o),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: selected.contains(o) ? B.ink : B.fill, borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (selected.contains(o)) ...[const Icon(Icons.check, size: 14, color: Colors.white), const SizedBox(width: 4)],
                  Text(o, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: selected.contains(o) ? Colors.white : B.ink)),
                ]),
              ),
            ),
          ),
      ]);
}

// ───────────────────────── Status ─────────────────────────

enum AmTone { success, warn, danger, dark, neutral }

class AmBadge extends StatelessWidget {
  final String text;
  final AmTone tone;
  const AmBadge(this.text, {super.key, this.tone = AmTone.neutral});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      AmTone.success => (B.success50, B.success),
      AmTone.warn => (B.yellow100, B.warnInk),
      AmTone.danger => (B.red50, B.red),
      AmTone.dark => (B.ink, Colors.white),
      AmTone.neutral => (B.fill, B.mute),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

/// Inline note: yellow (info/waiting), red (problem), green (good), neutral.
class AmNote extends StatelessWidget {
  final String text;
  final IconData icon;
  final AmTone tone;
  final Widget? child;
  const AmNote(this.text, {super.key, this.icon = Icons.info_outline, this.tone = AmTone.warn, this.child});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      AmTone.danger => (B.red50, B.red700),
      AmTone.success => (B.success50, B.success),
      AmTone.neutral || AmTone.dark => (B.fill, B.ink2),
      AmTone.warn => (B.yellow50, B.warnInk),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 8),
        Expanded(child: child ?? Text(text, style: TextStyle(fontSize: 13, color: fg, height: 1.4))),
      ]),
    );
  }
}

/// Step progress bar (wizard).
class AmProgress extends StatelessWidget {
  final int done;
  final int total;
  final String? label;
  const AmProgress({super.key, required this.done, required this.total, this.label});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text('$done of $total done', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const Spacer(),
          if (label != null) Text(label!, style: const TextStyle(color: B.mute, fontSize: 12.5)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: Container(height: 4, decoration: BoxDecoration(color: i < done ? B.red : B.line, borderRadius: BorderRadius.circular(4)))),
          ],
        ]),
      ]);
}

// ───────────────────────── Lists ─────────────────────────

/// Inset grouped list (iOS-settings style) with hairline separators.
class AmGroup extends StatelessWidget {
  final List<Widget> children;
  final String? header;
  const AmGroup({super.key, required this.children, this.header});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Text(header!.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
          ),
        Container(
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(18), boxShadow: B.sh1),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: B.line, indent: 14, endIndent: 14),
              children[i],
            ],
          ]),
        ),
      ]);
}

class AmRow extends StatelessWidget {
  final IconData? icon;
  final AmTone iconTone;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  const AmRow({super.key, this.icon, this.iconTone = AmTone.neutral, required this.title, this.subtitle, this.value, this.trailing, this.onTap});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (iconTone) {
      AmTone.danger => (B.red50, B.red),
      AmTone.warn => (B.yellow50, B.warnInk),
      AmTone.success => (B.success50, B.success),
      _ => (B.fill, B.ink),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          if (icon != null) ...[
            Container(width: 34, height: 34, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: fg)),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              if (subtitle != null) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: B.mute, fontSize: 12)),
            ]),
          ),
          if (value != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(value!, style: const TextStyle(color: B.mute, fontSize: 13))),
          trailing ?? (onTap != null ? const Icon(Icons.chevron_right, color: B.faint, size: 20) : const SizedBox.shrink()),
        ]),
      ),
    );
  }
}

class AmEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  const AmEmpty({super.key, required this.icon, required this.title, this.text, this.action});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 76, height: 76, decoration: const BoxDecoration(color: B.yellow50, shape: BoxShape.circle), child: Icon(icon, size: 32, color: B.warnInk)),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (text != null) ...[const SizedBox(height: 4), Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: B.mute, fontSize: 13))],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/// Bottom sheet with a grab handle and a title.
Future<T?> showAmSheet<T>(BuildContext context, {String? title, required WidgetBuilder child}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: B.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(B.rSheet))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (title != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              child(ctx),
            ]),
          ),
        ),
      ),
    );

// ───────────────────────── Pop-ups ─────────────────────────

/// Branded dialog: optional round icon, title, message (or custom [body]), up to two full-width buttons stacked.
/// Returns true for the primary button, false for the secondary, null when dismissed.
Future<bool?> showAmDialog(
  BuildContext context, {
  required String title,
  String? message,
  Widget? body,
  IconData? icon,
  AmTone tone = AmTone.neutral,
  String primary = 'OK',
  String? secondary,
  bool destructive = false,
  bool dismissible = true,
}) {
  final (bg, fg) = switch (tone) {
    AmTone.success => (B.success50, B.success),
    AmTone.danger => (B.red50, B.red),
    AmTone.warn => (B.yellow50, B.warnInk),
    _ => (B.fill, B.ink),
  };
  return showDialog<bool>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) => Dialog(
      backgroundColor: B.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (icon != null) ...[
            Center(child: Container(width: 56, height: 56, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Icon(icon, color: fg, size: 28))),
            const SizedBox(height: 14),
          ],
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: B.mute, height: 1.45)),
          ],
          if (body != null) ...[const SizedBox(height: 12), body],
          const SizedBox(height: 18),
          AmButton(primary, kind: destructive ? AmButtonKind.danger : AmButtonKind.primary, onPressed: () => Navigator.pop(ctx, true)),
          if (secondary != null) ...[
            const SizedBox(height: 6),
            AmButton(secondary, kind: AmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          ],
        ]),
      ),
    ),
  );
}

/// Yes/No confirmation. Resolves to true only when the user taps [confirm].
Future<bool> amConfirm(BuildContext context, {required String title, String? message, String confirm = 'Confirm', String cancel = 'Cancel', bool destructive = false, IconData? icon}) async =>
    await showAmDialog(context, title: title, message: message, primary: confirm, secondary: cancel, destructive: destructive, icon: icon, tone: destructive ? AmTone.danger : AmTone.neutral) == true;

/// Blocking "please wait" overlay (e.g. while a payment is verified). Close it with [hideAmLoading].
bool _amLoadingOpen = false;
int _amLoadingId = 0;

void showAmLoading(BuildContext context, [String text = 'Please wait…']) {
  final id = ++_amLoadingId;
  _amLoadingOpen = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: B.ink.withValues(alpha: 0.35),
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(20), boxShadow: B.sh2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: B.red)),
            const SizedBox(width: 14),
            Flexible(child: Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: B.ink, decoration: TextDecoration.none))),
          ]),
        ),
      ),
    ),
  ).whenComplete(() {
    if (id == _amLoadingId) _amLoadingOpen = false;
  });
}

/// Pops the overlay only if it is still open, so it never pops a real page.
void hideAmLoading(BuildContext context) {
  if (!_amLoadingOpen) return;
  _amLoadingOpen = false;
  Navigator.of(context, rootNavigator: true).pop();
}

/// Short message at the bottom: dark pill with a status icon (success / danger / warn / neutral).
void showAmToast(BuildContext context, String text, {AmTone tone = AmTone.neutral, Duration duration = const Duration(seconds: 3), String? actionLabel, VoidCallback? onAction}) {
  final (IconData icon, Color c) = switch (tone) {
    AmTone.success => (Icons.check_circle_rounded, B.success50),
    AmTone.danger => (Icons.error_rounded, B.red100),
    AmTone.warn => (Icons.info_rounded, B.yellow),
    _ => (Icons.info_outline_rounded, B.faint),
  };
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: B.ink,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      action: actionLabel == null ? null : SnackBarAction(label: actionLabel, textColor: B.yellow, onPressed: onAction ?? () {}),
      content: Row(children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500))),
      ]),
    ));
}

/// Full result sheet for payments/orders: big status icon, title, message, optional amount, one main button.
Future<void> showAmResult(
  BuildContext context, {
  required bool success,
  required String title,
  String? message,
  String? amount,
  String button = 'Done',
  VoidCallback? onButton,
  String? secondary,
  VoidCallback? onSecondary,
}) =>
    showAmSheet<void>(
      context,
      child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 4),
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: success ? B.success50 : B.red50, shape: BoxShape.circle),
            child: Icon(success ? Icons.check_rounded : Icons.close_rounded, size: 40, color: success ? B.success : B.red),
          ),
        ),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: B.ink)),
        if (amount != null) ...[
          const SizedBox(height: 4),
          Text(amount, textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: B.ink)),
        ],
        if (message != null) ...[
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: B.mute, height: 1.45)),
        ],
        const SizedBox(height: 20),
        AmButton(button, onPressed: () {
          Navigator.pop(ctx);
          onButton?.call();
        }),
        if (secondary != null) ...[
          const SizedBox(height: 6),
          AmButton(secondary, kind: AmButtonKind.text, onPressed: () {
            Navigator.pop(ctx);
            onSecondary?.call();
          }),
        ],
      ]),
    );

// ───────────────────────── Page pieces ─────────────────────────

/// Plain warm-white app bar with back + title (tools, notifications, horoscope).
AppBar toolAppBar(Widget title, {Widget? leading}) => AppBar(
  backgroundColor: B.bg,
  surfaceTintColor: B.bg,
  foregroundColor: B.ink,
  elevation: 0,
  centerTitle: false,
  leading: leading,
  title: DefaultTextStyle.merge(style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink), child: title),
);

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

/// White card with the brand's soft shadow (order, booking and checkout panels).
class AmCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const AmCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) => Container(padding: padding, decoration: B.card(B.rCard), child: child);
}

/// Ticket card of label/value rows with dashed-look separators.
class AmKv extends StatelessWidget {
  final List<(String, String)> rows;
  final (String, String)? total;
  const AmKv({super.key, required this.rows, this.total});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: B.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rows[i].$1, style: const TextStyle(color: B.mute, fontSize: 13)),
                const SizedBox(width: 12),
                Expanded(child: SelectableText(rows[i].$2, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: B.ink))),
              ]),
            ),
          ],
          if (total != null) ...[
            const Divider(height: 1, color: B.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Text(total!.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const Spacer(),
                Text(total!.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              ]),
            ),
          ],
        ]),
      );
}

/// Small grey caps heading used inside cards ("READING", "YOUR LUCKY NUMBER").
class ToolOver extends StatelessWidget {
  final String text;
  final TextAlign align;
  const ToolOver(this.text, {super.key, this.align = TextAlign.start});
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: align,
    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute),
  );
}

/// AmField look for pickers (date / time): label above, tappable box, optional red error below.
class AmPickField extends StatelessWidget {
  final String label;
  final String? value;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;
  final String? errorText;
  const AmPickField({super.key, required this.label, required this.value, required this.onTap, this.hint = 'Select', this.icon = Icons.calendar_today_outlined, this.errorText});

  @override
  Widget build(BuildContext context) {
    final err = errorText != null;
    final empty = value == null || value!.isEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(label, style: B.label),
      ),
      Semantics(
        button: true,
        label: label,
        value: value,
        child: InkWell(
          borderRadius: BorderRadius.circular(B.rField),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: err ? B.red50 : B.surface,
              borderRadius: BorderRadius.circular(B.rField),
              border: Border.all(color: err ? B.red : B.line, width: err ? 1.5 : 1),
            ),
            child: Row(children: [
              Expanded(
                child: Text(empty ? hint : value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: empty ? FontWeight.w400 : FontWeight.w500, color: empty ? B.faint : B.ink)),
              ),
              Icon(icon, size: 18, color: B.faint),
            ]),
          ),
        ),
      ),
      if (err)
        Padding(
          padding: const EdgeInsets.only(left: 2, top: 6),
          child: Text(errorText!, style: const TextStyle(fontSize: 12, color: B.red, fontWeight: FontWeight.w500)),
        ),
    ]);
  }
}

/// One icon + tone per topic, so profile, notifications, help and the home quick actions match.
abstract final class AmTopic {
  static const wallet = (Icons.account_balance_wallet_outlined, AmTone.warn);
  static const call = (Icons.call_outlined, AmTone.danger);
  static const chat = (Icons.chat_bubble_outline, AmTone.danger);
  static const orders = (Icons.shopping_bag_outlined, AmTone.neutral);
  static const bookings = (Icons.event_note_outlined, AmTone.danger);
}

/// Every network image in the app goes through this, so they all show the same loading placeholder
/// (grey box + spinner, like the home banner) instead of popping in from blank. [loading] replaces the default.
/// Uses frameBuilder, not loadingBuilder: loadingBuilder's progress is also null while the request hasn't sent
/// its first byte yet (slow network), which drew an empty white box until the download started.
Widget netImage(
  String url, {
  double? width,
  double? height,
  BoxFit? fit,
  AlignmentGeometry alignment = Alignment.center,
  bool gaplessPlayback = false,
  ImageErrorWidgetBuilder? errorBuilder,
  Widget? loading,
}) =>
    Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      gaplessPlayback: gaplessPlayback,
      errorBuilder: errorBuilder,
      // No frame yet → spinner underneath; with gaplessPlayback the previous picture still paints on top of it
      frameBuilder: (_, child, frame, sync) => frame != null || sync
          ? child
          : Stack(fit: StackFit.passthrough, children: [Positioned.fill(child: loading ?? const ImageLoading()), child]),
    );

/// The image loading placeholder: grey box with a spinner sized to the image (small for avatars).
class ImageLoading extends StatelessWidget {
  const ImageLoading({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final side = c.biggest.shortestSide;
        final size = side.isFinite ? (side / 3).clamp(12.0, 30.0) : 24.0;
        return Container(
          color: B.fill,
          alignment: Alignment.center,
          child: SizedBox(width: size, height: size, child: CircularProgressIndicator(strokeWidth: size > 20 ? 3 : 2, color: B.red)),
        );
      });
}
