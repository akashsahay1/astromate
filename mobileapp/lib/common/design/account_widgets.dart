import 'package:flutter/material.dart';

/// Client design "account sheet" pieces (Lovable routes/profile.tsx: .account-sheet / -panel / -option / -primary).
class AC {
  AC._();
  static const sheet = Color(0xFFF4F4F9);
  static const card = Colors.white;
  static const ink = Color(0xFF111111);
  static const mute = Color(0xFF6B6B70);
  static const line = Color(0xFFE6E6E8);
  static const accent = Color(0xFF33307E);

  static InputDecoration input({String? hint, Widget? suffix, String? prefix}) => InputDecoration(
        hintText: hint,
        prefixText: prefix,
        suffixIcon: suffix,
        isDense: true,
        filled: true,
        fillColor: card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        hintStyle: const TextStyle(color: mute, fontSize: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: line)),
        disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: accent, width: 1.5)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFB3261E))),
      );
}

/// Grey page with a round white back button and a title.
class AccountScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const AccountScaffold({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AC.sheet,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              Material(
                color: AC.card,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.maybePop(context),
                  child: const SizedBox(width: 40, height: 40, child: Icon(Icons.chevron_left, color: AC.ink, semanticLabel: 'Back')),
                ),
              ),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: AC.ink)),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              children: [
                for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class AccountPanel extends StatelessWidget {
  final List<Widget> children;
  const AccountPanel({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AC.card, border: Border.all(color: AC.line), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
        ]),
      );
}

/// Indigo label + field + optional hint underneath.
class AccountField extends StatelessWidget {
  final String label;
  final Widget child;
  final String? hint;
  const AccountField({super.key, required this.label, required this.child, this.hint});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent)),
        const SizedBox(height: 6),
        child,
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint!, style: const TextStyle(fontSize: 11, color: AC.mute)),
        ],
      ]);
}

/// Equal-width choice buttons; selected one is filled indigo.
class AccountSegments extends StatelessWidget {
  final List<String> options;
  final String? value;
  final ValueChanged<String> onChanged;
  final List<String>? labels;
  const AccountSegments({super.key, required this.options, required this.value, required this.onChanged, this.labels});

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: AccountOption(labels?[i] ?? options[i], selected: options[i] == value, onTap: () => onChanged(options[i]))),
        ],
      ]);
}

class AccountOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool pill;
  const AccountOption(this.label, {super.key, required this.selected, required this.onTap, this.pill = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AC.accent : AC.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pill ? 20 : 10),
            side: BorderSide(color: selected ? AC.accent : AC.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(pill ? 20 : 10),
            onTap: onTap,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              // widthFactor 1: hug the label in a Wrap (pills); segments still fill via Expanded
              child: Center(
                widthFactor: 1,
                child: Text(label, style: TextStyle(color: selected ? AC.card : AC.mute, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );
}

class AccountPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  const AccountPrimaryButton(this.label, {super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          height: 42,
          child: ElevatedButton(
            onPressed: busy ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: AC.accent,
              foregroundColor: AC.card,
              disabledBackgroundColor: AC.accent.withValues(alpha: 0.5),
              disabledForegroundColor: AC.card,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AC.card))
                : Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}
