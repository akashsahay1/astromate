import 'package:material_ui/material_ui.dart';
import 'brand.dart';

/// Grey page with a round white back button and a title.
class AccountScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const AccountScaffold({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.maybePop(context),
                  child: const SizedBox(width: 40, height: 40, child: Icon(Icons.chevron_left, color: B.ink, semanticLabel: 'Back')),
                ),
              ),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: B.ink)),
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

/// Pill/segment choice: selected one is filled red.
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
          color: selected ? B.red : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pill ? 20 : 10),
            side: BorderSide(color: selected ? B.red : B.line),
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
                child: Text(label, style: TextStyle(color: selected ? Colors.white : B.mute, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );
}
