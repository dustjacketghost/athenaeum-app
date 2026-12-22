import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/tints.dart';
import '../taxonomy/taxonomy_widgets.dart';
import 'filter_data.dart';
import 'filter_fields.dart';
import 'filter_rules.dart';
import 'filter_values.dart';

/// The library's Filter tab on a BookOrbit server, built like the website's
/// filter panel (`FilterPanel.vue`): the active filters on top, then every
/// field to add one, grouped Book, Reading, CAWPILE, Library and files,
/// Metadata and Custom fields. A field opens its own screen; a rule joins
/// the filter as soon as it has a value, and every change applies at once.
class StacksFilterPanel extends StatefulWidget {
  const StacksFilterPanel({
    super.key,
    required this.initialGroup,
    required this.data,
    required this.onChanged,
    required this.onDone,
    this.onAdvanced,
    this.showExplicit = true,
    this.showDownloaded = true,
    this.suggestions = const {},
  });

  /// The filter as it stands, or null for none.
  final Map<String, dynamic>? initialGroup;
  final FilterPanelData? data;

  /// Every change, with null once the last rule is gone.
  final ValueChanged<Map<String, dynamic>?> onChanged;
  final VoidCallback onDone;

  /// Opens the full rule builder (groups, any-of) on the filter and answers
  /// what it became, or null when it was left unchanged.
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic>? group)? onAdvanced;

  final bool showExplicit;
  final bool showDownloaded;

  /// Values a list field offers before anything is typed, by field.
  final Map<String, List<String>> suggestions;

  @override
  State<StacksFilterPanel> createState() => StacksFilterPanelState();
}

class _Editing {
  Map<String, dynamic> draft;

  /// Where the rule sits in the filter, or null while it has no value.
  int? index;

  /// Where it goes back in once it has a value again.
  int slot;
  final bool fromFields;

  _Editing(this.draft, this.index, this.slot, this.fromFields);
}

@visibleForTesting
class StacksFilterPanelState extends State<StacksFilterPanel> {
  late Map<String, dynamic> _group;
  _Editing? _editing;
  int _session = 0;
  final _search = TextEditingController();
  String _query = '';

  List<CustomFilterField> _custom = const [];
  bool _cawpile = false;
  List<String> _libraries = const [];

  int? _count;
  Timer? _countTimer;
  int _countGen = 0;

  List<Map<String, dynamic>> get _rules =>
      [for (final n in _group['rules'] as List) n as Map<String, dynamic>];

  /// The filter as it stands now.
  Map<String, dynamic>? get group => _rules.isEmpty ? null : _group;

  @override
  void initState() {
    super.initState();
    _group = widget.initialGroup == null ? emptyGroup() : decodeFilterGroup(encodeFilterGroup(widget.initialGroup))!;
    _loadExtras();
    _scheduleCount();
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    final data = widget.data;
    if (data == null) return;
    final results = await Future.wait<Object?>([data.customFields(), data.cawpileEnabled(), data.libraryNames(), data.loadAgeGroups()]);
    if (!mounted) return;
    setState(() {
      _custom = results[0] as List<CustomFilterField>;
      _cawpile = results[1] as bool;
      _libraries = results[2] as List<String>;
    });
  }

  void _scheduleCount() {
    _countTimer?.cancel();
    final data = widget.data;
    if (data == null) return;
    final gen = ++_countGen;
    // The Downloaded rule is the phone's own, which the server can't count.
    if (downloadedRule(group) != null) {
      setState(() => _count = null);
      return;
    }
    _countTimer = Timer(const Duration(milliseconds: 400), () async {
      final count = await data.matchCount(serverGroup(group));
      if (!mounted || gen != _countGen) return;
      setState(() => _count = count);
    });
  }

  void _write(List<Map<String, dynamic>> next) {
    setState(() => _group = {..._group, 'rules': next});
    widget.onChanged(group);
    _scheduleCount();
  }

  void _applyDraft(Map<String, dynamic> draft) {
    final current = _editing;
    if (current == null) return;
    final next = _rules;
    var index = current.index;
    var slot = current.slot;
    if (isRuleComplete(draft)) {
      if (index != null && index < next.length) {
        next[index] = draft;
      } else {
        index = slot.clamp(0, next.length);
        next.insert(index, draft);
      }
      _write(next);
    } else if (index != null) {
      next.removeAt(index);
      slot = index;
      index = null;
      _write(next);
    }
    setState(() {
      current
        ..draft = draft
        ..index = index
        ..slot = slot;
    });
  }

  void _pickField(FilterFieldDef field) {
    // A checklist field already filtered on opens that filter rather than
    // starting a second one, as on the website.
    final existing = _rules.indexWhere((n) =>
        n['type'] == 'rule' &&
        n['field'] == field.key &&
        ((field.kind == FilterKind.list && listOperators.contains(n['operator'])) ||
            field.kind == FilterKind.downloaded));
    if (existing >= 0) {
      _editAt(existing);
      return;
    }
    setState(() {
      _session++;
      _editing = _Editing(defaultRule(field), null, _rules.length, true);
    });
    _applyDraft(_editing!.draft);
  }

  Future<void> _editAt(int index) async {
    final node = _rules[index];
    final field = node['type'] == 'rule' ? filterFieldOf('${node['field']}', _custom) : null;
    if (field == null) {
      await _advanced();
      return;
    }
    setState(() {
      _session++;
      _editing = _Editing(Map<String, dynamic>.from(node), index, index, true);
    });
  }

  void _removeAt(int index) => _write(_rules..removeAt(index));

  void _clearAll() => _write(const []);

  void _back() => setState(() => _editing = null);

  void _removeEditing() {
    final current = _editing;
    if (current?.index != null) _write(_rules..removeAt(current!.index!));
    _back();
  }

  Future<void> _advanced() async {
    final open = widget.onAdvanced;
    if (open == null) return;
    final result = await open(group);
    if (!mounted || result == null) return;
    final lifted = liftDownloaded(result);
    final rules = [for (final n in (lifted['rules'] as List? ?? const [])) n as Map<String, dynamic>];
    setState(() => _group = {...lifted, 'rules': rules});
    widget.onChanged(group);
    _scheduleCount();
  }

  @override
  Widget build(BuildContext context) {
    final editing = _editing;
    if (editing != null) {
      final field = filterFieldOf('${editing.draft['field']}', _custom)!;
      return FilterRuleEditor(
        key: ValueKey('rule-$_session'),
        field: field,
        rule: editing.draft,
        data: widget.data,
        libraries: _libraries,
        suggestions: widget.suggestions[field.key] ?? const [],
        removable: editing.index != null,
        count: _count,
        onChanged: _applyDraft,
        onBack: _back,
        onRemove: _removeEditing,
        onDone: widget.onDone,
      );
    }
    return _fields(context);
  }

  bool _offered(FilterFieldDef f) {
    if (f.group == FilterGroup.cawpile && !_cawpile) return false;
    if (f.key == 'explicit' && !widget.showExplicit) return false;
    if (f.key == downloadedField && !widget.showDownloaded) return false;
    return true;
  }

  Widget _fields(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final needle = _query.trim().toLowerCase();
    final all = [...filterFields.where(_offered), ..._custom.map(customFieldDef)];
    final shown = needle.isEmpty ? all : all.where((f) => f.label.toLowerCase().contains(needle)).toList();
    final active = _rules;
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          children: [
            FilterSearchBox(controller: _search, hint: 'Filter by…', onChanged: (v) => setState(() => _query = v)),
            if (active.isNotEmpty && needle.isEmpty) ...[
              FilterSectionLabel('Active',
                  trailing: TextButton(
                    onPressed: _clearAll,
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    child: Text('Clear all', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                  )),
              for (var i = 0; i < active.length; i++)
                _ActiveRow(
                  icon: _nodeIcon(active[i], cs.primary),
                  parts: active[i]['type'] == 'group'
                      ? (field: groupLabel(active[i]), op: '', value: null)
                      : ruleParts(l, active[i], _custom),
                  onTap: () => _editAt(i),
                  onRemove: () => _removeAt(i),
                ),
              Padding(padding: const EdgeInsets.only(top: 6), child: Divider(height: 1, color: cs.outlineVariant)),
              const FilterSectionLabel('Add a filter'),
            ],
            for (final g in FilterGroup.values) ..._groupRows(g, shown, cs),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Nothing matches "$_query".', style: TextStyle(color: cs.onSurfaceVariant)),
              ),
          ],
        ),
      ),
      if (widget.onAdvanced != null)
        DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.outlineVariant))),
          child: InkWell(
            onTap: _advanced,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(30, 14, 30, 14),
              child: Row(children: [
                Icon(LucideIcons.slidersHorizontal, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(child: Text('Advanced builder', style: TextStyle(fontSize: 14, color: cs.onSurface))),
                Text('Groups, any-of', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _nodeIcon(Map<String, dynamic> node, Color color) {
    if (node['type'] == 'group') return Icon(LucideIcons.group, size: 20, color: color);
    final field = filterFieldOf('${node['field']}', _custom);
    if (field == null) return Icon(LucideIcons.funnel, size: 20, color: color);
    return FilterFieldIcon(field, size: 20, color: color);
  }

  List<Widget> _groupRows(FilterGroup g, List<FilterFieldDef> shown, ColorScheme cs) {
    final fields = shown.where((f) => f.group == g).toList();
    if (fields.isEmpty) return const [];
    return [
      FilterSectionLabel(filterGroupLabel(g)),
      for (final f in fields)
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _pickField(f),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              FilterFieldIcon(f, size: 20, color: cs.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(child: Text(f.label, style: TextStyle(fontSize: 14, color: cs.onSurface))),
              Icon(LucideIcons.chevronRight, size: 16, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
            ]),
          ),
        ),
    ];
  }
}

/// A field's icon: its font icon, or the Middle Grade backpack for Age group.
class FilterFieldIcon extends StatelessWidget {
  const FilterFieldIcon(this.field, {super.key, required this.size, required this.color});
  final FilterFieldDef field;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => field.usesAgeGroupIcon
      ? TaxonomyIcon(icon: 'solar:backpack-linear', size: size, color: color)
      : Icon(field.icon ?? LucideIcons.funnel, size: size, color: color);
}

class _ActiveRow extends StatelessWidget {
  const _ActiveRow({required this.icon, required this.parts, required this.onTap, required this.onRemove});
  final Widget icon;
  final ({String field, String op, String? value}) parts;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: cs.primary.withValues(alpha: Tints.soft),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
            child: Row(children: [
              icon,
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: parts.field, style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w600)),
                    if (parts.op.isNotEmpty) TextSpan(text: ' ${parts.op}', style: TextStyle(color: cs.onSurfaceVariant)),
                    if (parts.value != null)
                      TextSpan(text: ' ${parts.value}', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
                  ]),
                  style: const TextStyle(fontSize: 14),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 16, color: cs.onSurfaceVariant),
              IconButton(
                tooltip: 'Remove ${parts.field}',
                onPressed: onRemove,
                icon: Icon(LucideIcons.x, size: 18, color: cs.onSurfaceVariant),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class FilterSectionLabel extends StatelessWidget {
  const FilterSectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, trailing == null ? 14 : 6, 0, trailing == null ? 6 : 0),
      child: Row(children: [
        Expanded(
          child: Text(text.toUpperCase(),
              style: TextStyle(
                  fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant.withValues(alpha: 0.8))),
        ),
        ?trailing,
      ]),
    );
  }
}

class FilterSearchBox extends StatelessWidget {
  const FilterSearchBox({super.key, required this.controller, required this.hint, required this.onChanged});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(fontSize: 14, color: cs.onSurface),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        prefixIcon: Icon(LucideIcons.search, size: 18, color: cs.onSurfaceVariant),
        filled: true,
        fillColor: cs.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cs.outlineVariant)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cs.outlineVariant)),
      ),
    );
  }
}
