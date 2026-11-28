import 'package:material_ui/material_ui.dart';

import '../../common/design/brand.dart';

/// Top of the Call / Chat tabs (approved design): left title + search toggle, then a row of
/// category chips (All, skills…, Filter). Selected chip = near-black, as in AmChips.
class ExpertListTop extends StatefulWidget {
  final String title;
  final TextEditingController searchController;
  final List<String> skills;
  final String? selectedSkill; // null = All
  final ValueChanged<String?> onSkill;
  final VoidCallback onFilter;
  final bool filterActive;
  const ExpertListTop({
    super.key,
    required this.title,
    required this.searchController,
    required this.skills,
    required this.selectedSkill,
    required this.onSkill,
    required this.onFilter,
    this.filterActive = false,
  });

  @override
  State<ExpertListTop> createState() => _ExpertListTopState();
}

class _ExpertListTopState extends State<ExpertListTop> {
  late bool _searching = widget.searchController.text.isNotEmpty;

  Widget _chip(String label, bool on, VoidCallback onTap, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Semantics(
      selected: on,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: on ? B.ink : B.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? B.ink : B.line)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: on ? Colors.white : B.ink), const SizedBox(width: 4)],
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: on ? Colors.white : B.ink)),
          ]),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 8, 4),
          child: Row(children: [
            Expanded(
              child: _searching
                  ? TextField(
                      controller: w.searchController,
                      autofocus: true,
                      cursorColor: B.red,
                      style: const TextStyle(fontSize: 15, color: B.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: B.surface,
                        hintText: 'Search by name or skill',
                        hintStyle: const TextStyle(color: B.faint),
                        prefixIcon: const Icon(Icons.search, size: 20, color: B.mute),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.line)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.line)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.ink, width: 1.5)),
                      ),
                    )
                  : Text(w.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink)),
            ),
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search',
              onPressed: () {
                if (_searching) w.searchController.clear();
                setState(() => _searching = !_searching);
              },
              icon: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: B.surface, shape: BoxShape.circle, boxShadow: B.sh1),
                child: Icon(_searching ? Icons.close : Icons.search, size: 20, color: B.ink),
              ),
            ),
          ]),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 10, 4),
            children: [
              _chip('All', w.selectedSkill == null && !w.filterActive, () => w.onSkill(null)),
              for (final s in w.skills) _chip(s, w.selectedSkill == s, () => w.onSkill(w.selectedSkill == s ? null : s)),
              _chip('Filter', w.filterActive, w.onFilter, icon: Icons.tune),
            ],
          ),
        ),
      ],
    );
  }
}
