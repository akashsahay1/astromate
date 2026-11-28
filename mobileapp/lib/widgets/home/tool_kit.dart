import 'package:material_ui/material_ui.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';

/// Shared frame for the free tools (kundli, milan, Lo Shu, lucky numbers, panchang):
/// warm-white page, plain app bar with back + title, cards spaced 12, optional sticky [dock].
class ToolScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? dock;
  final ScrollController? controller;
  const ToolScaffold({super.key, required this.title, required this.children, this.dock, this.controller});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: B.bg,
    appBar: AppBar(
      backgroundColor: B.bg,
      surfaceTintColor: B.bg,
      foregroundColor: B.ink,
      elevation: 0,
      centerTitle: false,
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
    ),
    body: ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
      ],
    ),
    bottomNavigationBar: dock == null ? null : AmDock(children: dock!),
  );
}

/// White card with the brand's soft shadow; children spaced 12.
class ToolCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  const ToolCard({super.key, required this.children, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard - 4), boxShadow: B.sh1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
      ],
    ),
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
        child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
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
