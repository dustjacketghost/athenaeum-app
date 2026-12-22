import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/read_status.dart';
import '../../widgets/tints.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../taxonomy/age_groups.dart';
import '../taxonomy/taxonomy_widgets.dart';
import 'filter_data.dart';
import 'filter_fields.dart';
import 'filter_panel.dart';

/// One filter's screen, as the website's `FilterRuleEditor.vue`: the field
/// and its operator on top, the field's own control in the middle, and the
/// live count with Done at the foot. Every change is handed up at once.
class FilterRuleEditor extends StatelessWidget {
  const FilterRuleEditor({
    super.key,
    required this.field,
    required this.rule,
    required this.data,
    required this.onChanged,
    required this.onBack,
    required this.onRemove,
    required this.onDone,
    this.libraries = const [],
    this.suggestions = const [],
    this.removable = false,
    this.count,
  });

  final FilterFieldDef field;
  final Map<String, dynamic> rule;
  final FilterPanelData? data;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final VoidCallback onBack;
  final VoidCallback onRemove;
  final VoidCallback onDone;
  final List<String> libraries;
  final List<String> suggestions;
  final bool removable;
  final int? count;

  String get _op => '${rule['operator']}';

  void _set(String key, Object? value) {
    final next = Map<String, dynamic>.from(rule);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    onChanged(next);
  }

  void _pickOperator(String op) => onChanged(withOperator(rule, op, field.kind));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ops = rankedOperators(field);
    final choice = field.kind == FilterKind.choice || field.kind == FilterKind.downloaded;
    final complete = isRuleComplete(rule);
    final live = !complete
        ? 'Not applied until it has a value'
        : (count == null ? '' : (count == 1 ? '1 book matches' : '${_thousands(count!)} books match'));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Back to fields',
            onPressed: onBack,
            icon: Icon(LucideIcons.arrowLeft, size: 20, color: cs.onSurfaceVariant),
          ),
          FilterFieldIcon(field, size: 20, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(field.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: cs.onSurface)),
          ),
          if (removable)
            IconButton(
              tooltip: 'Remove this filter',
              onPressed: onRemove,
              icon: Icon(LucideIcons.trash2, size: 18, color: cs.onSurfaceVariant),
            ),
        ]),
      ),
      if (!choice && ops.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: _operatorMenu(cs, ops),
        ),
      Divider(height: 1, color: cs.outlineVariant),
      Expanded(child: _value(context, ops, choice)),
      DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.outlineVariant))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 16, 8),
          child: Row(children: [
            Expanded(child: Text(live, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant))),
            FilledButton(onPressed: onDone, child: const Text('Done')),
          ]),
        ),
      ),
    ]);
  }

  Widget _operatorMenu(ColorScheme cs, List<String> ops) => PopupMenuButton<String>(
        tooltip: 'Change operator',
        initialValue: _op,
        onSelected: _pickOperator,
        itemBuilder: (_) => [
          for (final op in ops) CheckedPopupMenuItem(value: op, checked: op == _op, child: Text(operatorLabel(op))),
        ],
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(children: [
            Expanded(child: Text(operatorLabel(_op), style: TextStyle(fontSize: 14, color: cs.onSurface))),
            Icon(LucideIcons.chevronDown, size: 18, color: cs.onSurfaceVariant),
          ]),
        ),
      );

  Widget _value(BuildContext context, List<String> ops, bool choice) {
    final cs = Theme.of(context).colorScheme;
    const pad = EdgeInsets.fromLTRB(16, 10, 16, 16);
    if (choice) {
      return ListView(padding: pad, children: [
        for (final op in ops)
          ChoiceRow(label: _capital(operatorLabel(op, field: field.key)), selected: op == _op, onTap: () => _pickOperator(op)),
      ]);
    }
    if (_op == 'isEmpty' || _op == 'isNotEmpty') {
      return ListView(padding: pad, children: [
        Text(_op == 'isEmpty' ? 'Books where ${field.label} is empty.' : 'Books where ${field.label} has a value.',
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
      ]);
    }
    switch (field.kind) {
      case FilterKind.list when listOperators.contains(_op):
        return FilterListValues(
          field: field,
          value: [for (final v in rule['value'] as List? ?? const []) '$v'],
          data: data,
          libraries: libraries,
          suggestions: suggestions,
          onChanged: (values) => _set('value', values),
        );
      case FilterKind.rating:
        return ListView(padding: pad, children: [_stars(cs)]);
      case FilterKind.date:
        return FilterDateValue(rule: rule, onChanged: onChanged);
      case FilterKind.number:
        return FilterNumberValue(rule: rule, onChanged: onChanged);
      case FilterKind.option:
        return ListView(padding: pad, children: [
          for (final v in cawpileKinds)
            ChoiceRow(
              label: filterValueLabel(AppLocalizations.of(context)!, field.key, v),
              selected: rule['value'] == v,
              onTap: () => _set('value', v),
            ),
        ]);
      default:
        return ListView(padding: pad, children: [
          FilterTextValue(
            initial: rule['value'] is String || rule['value'] is num ? '${rule['value']}' : '',
            label: field.label,
            onChanged: (v) => _set('value', v.isEmpty ? null : v),
          ),
        ]);
    }
  }

  Widget _stars(ColorScheme cs) {
    final value = rule['value'] is num ? (rule['value'] as num).round() : 0;
    final text = value == 0
        ? ''
        : switch (_op) {
            'gte' => '$value and up',
            'lte' => '$value and below',
            'gt' => 'More than $value',
            'lt' => 'Less than $value',
            _ => 'Exactly $value',
          };
    return Row(children: [
      for (var i = 1; i <= 5; i++)
        IconButton(
          tooltip: i == 1 ? '1 star' : '$i stars',
          onPressed: () => onChanged({...rule, 'value': i}),
          icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 30, color: i <= value ? cs.primary : cs.onSurfaceVariant),
        ),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant))),
    ]);
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _thousands(int n) {
  final s = '$n';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// A row with a round mark, one of several choices.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? cs.primary.withValues(alpha: Tints.soft) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 20, color: selected ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        color: selected ? cs.primary : cs.onSurface,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A row with a tick box, one of several values.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.label, required this.checked, required this.onTap, this.sub, this.icon});
  final String label;
  final String? sub;
  final Widget? icon;
  final bool checked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
        color: checked ? cs.primary.withValues(alpha: Tints.soft) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              Icon(checked ? LucideIcons.squareCheck : LucideIcons.square,
                  size: 20, color: checked ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 12),
              if (icon != null) ...[icon!, const SizedBox(width: 10)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 14,
                          color: checked ? cs.primary : cs.onSurface,
                          fontWeight: checked ? FontWeight.w600 : FontWeight.w400)),
                  if (sub != null) Text(sub!, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
        ),
        ),
      ),
    );
  }
}

class _Option {
  final String value;
  final String label;
  final String? sub;
  final Widget? icon;
  const _Option(this.value, this.label, {this.sub, this.icon});
}

/// A list field's values as a checklist. Short, known lists show whole;
/// open-ended ones (authors, series, genres) search the server as you type,
/// starting from the library's own names where the app has them. Values
/// already chosen stay pinned at the top.
class FilterListValues extends StatefulWidget {
  const FilterListValues({
    super.key,
    required this.field,
    required this.value,
    required this.data,
    required this.onChanged,
    this.libraries = const [],
    this.suggestions = const [],
  });

  final FilterFieldDef field;
  final List<String> value;
  final FilterPanelData? data;
  final ValueChanged<List<String>> onChanged;
  final List<String> libraries;
  final List<String> suggestions;

  @override
  State<FilterListValues> createState() => _FilterListValuesState();
}

class _FilterListValuesState extends State<FilterListValues> {
  static const _cap = 80;
  final _search = TextEditingController();
  String _query = '';
  late final List<String> _pinned = [...widget.value];
  List<String> _results = const [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    AgeGroupMemory.groups.addListener(_ageGroupsChanged);
  }

  void _ageGroupsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AgeGroupMemory.groups.removeListener(_ageGroupsChanged);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  String get _key => widget.field.key;

  List<_Option>? _fixed(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    switch (_key) {
      case 'ageGroup':
        return [
          for (final g in AgeGroupMemory.groups.value)
            _Option('${g.id}', g.name,
                sub: g.ages,
                icon: TaxonomyIcon(
                  icon: g.icon,
                  size: 20,
                  color: ageGroupColor(cs.primary, AgeGroupMemory.slotOf(g), Theme.of(context).brightness),
                )),
        ];
      case 'authorGender':
        return [for (final g in authorGenders) _Option(g, filterValueLabel(l, _key, g))];
      case 'readStatus':
        return [for (final s in pickableReadStatuses(keep: _pinned)) _Option(s, readStatusLabel(l, s))];
      case 'format':
        return [for (final f in filterFormats) _Option(f, formatName(f))];
      case 'library':
        return [for (final name in [...widget.libraries]..sort()) _Option(name, name)];
      default:
        return null;
    }
  }

  void _onQuery(String q) {
    setState(() => _query = q);
    _debounce?.cancel();
    final source = widget.field.searchSource;
    final data = widget.data;
    if (source == null || data == null || q.trim().isEmpty) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final found = await data.search(source, q);
      if (!mounted || _query != q) return;
      setState(() => _results = found);
    });
  }

  void _toggle(String value) {
    final next = [...widget.value];
    if (next.contains(value)) {
      next.remove(value);
    } else {
      if (next.length >= maxRuleValues) return;
      next.add(value);
      if (!_pinned.contains(value)) _pinned.add(value);
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final fixed = _fixed(context);
    final needle = _query.trim().toLowerCase();
    bool matches(_Option o) => needle.isEmpty || o.label.toLowerCase().contains(needle);
    _Option optionFor(String v) =>
        fixed?.where((o) => o.value == v).firstOrNull ?? _Option(v, filterValueLabel(l, _key, v));
    final pinned = _pinned.map(optionFor).where(matches).toList();
    final pinnedSet = _pinned.toSet();
    final List<_Option> rest;
    if (fixed != null) {
      rest = fixed.where((o) => !pinnedSet.contains(o.value) && matches(o)).toList();
    } else {
      final pool = needle.isEmpty ? widget.suggestions : {..._results, ...widget.suggestions.where((s) => s.toLowerCase().contains(needle))};
      rest = [for (final v in pool) if (!pinnedSet.contains(v)) _Option(v, v)];
    }
    final options = [...pinned, ...rest];
    final shown = options.take(_cap).toList();
    final searchable = widget.field.searchSource != null || (fixed?.length ?? 0) > 8;
    final chosen = widget.value.toSet();
    final full = chosen.length >= maxRuleValues;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        if (searchable) ...[
          FilterSearchBox(controller: _search, hint: 'Search ${widget.field.label.toLowerCase()}', onChanged: _onQuery),
          const SizedBox(height: 10),
        ],
        if (full)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text('Up to $maxRuleValues at once', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ),
        for (final o in shown)
          CheckRow(
            label: o.label,
            sub: o.sub,
            icon: o.icon,
            checked: chosen.contains(o.value),
            onTap: full && !chosen.contains(o.value) ? null : () => _toggle(o.value),
          ),
        if (options.length > shown.length)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('${options.length - shown.length} more. Type to narrow.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(needle.isEmpty ? 'Type to find more' : 'Nothing matches "$_query".',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ),
      ],
    );
  }
}

/// A text box that keeps what was typed while the rule follows it.
class FilterTextValue extends StatefulWidget {
  const FilterTextValue({
    super.key,
    required this.initial,
    required this.label,
    required this.onChanged,
    this.number = false,
    this.suffix,
    this.invalid = false,
  });
  final String initial;
  final String label;
  final ValueChanged<String> onChanged;
  final bool number;
  final String? suffix;
  final bool invalid;

  @override
  State<FilterTextValue> createState() => _FilterTextValueState();
}

class _FilterTextValueState extends State<FilterTextValue> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      style: TextStyle(fontSize: 14, color: cs.onSurface),
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        suffixText: widget.suffix,
        errorText: widget.invalid ? '' : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

/// A number filter: quick picks where a field has them (page counts,
/// metadata score), the rating site for community ratings, then the value,
/// with a second box for "between". File sizes are typed in MB, site ratings
/// on the reader's rating scale.
class FilterNumberValue extends StatefulWidget {
  const FilterNumberValue({super.key, required this.rule, required this.onChanged});
  final Map<String, dynamic> rule;
  final ValueChanged<Map<String, dynamic>> onChanged;

  @override
  State<FilterNumberValue> createState() => _FilterNumberValueState();
}

class _FilterNumberValueState extends State<FilterNumberValue> {
  // Bumped by a quick pick so the boxes show its numbers; typing leaves it
  // alone so the box being typed in keeps focus.
  int _picks = 0;

  Map<String, dynamic> get rule => widget.rule;
  ValueChanged<Map<String, dynamic>> get onChanged => widget.onChanged;

  String get _field => '${rule['field']}';
  bool get _fileSize => _field == 'fileSize';

  String _shown(Object? v) {
    if (v is! num) return v is String ? v : '';
    if (_fileSize) return '${(v / bytesPerMib * 100).round() / 100}';
    if (_field == 'communityRating') return siteRatingText(v);
    if (_field == 'cawpileScore') return v.toStringAsFixed(1);
    return '$v';
  }

  num? _parse(String text) {
    final n = num.tryParse(text.trim());
    if (n == null || !n.isFinite) return null;
    if (!cawpileValueOk(_field, n)) return null;
    if (_field == 'communityRating') return siteRatingStars(n);
    return _fileSize ? (n * bytesPerMib).round() : n;
  }

  void _set(String key, String text) {
    final next = Map<String, dynamic>.from(rule);
    final n = _parse(text);
    if (n == null) {
      next.remove(key);
    } else {
      next[key] = n;
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final presets = numberPresets[_field] ?? const [];
    final between = rule['operator'] == 'between';
    final suffix = _fileSize
        ? 'MB'
        : _field == 'communityRating'
            ? '/${RatingMemory.scale.value.max}'
            : null;
    return ListView(
      key: ValueKey('number-${rule['operator']}-$_picks'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        if (presets.isNotEmpty) ...[
          const FilterSectionLabel('Quick picks'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in presets)
              ChoiceChip(
                label: Text(p.label),
                selected: matchesNumberPreset(rule, p),
                onSelected: (_) {
                  final next = {...rule, 'operator': p.operator, 'value': p.value};
                  if (p.valueTo == null) {
                    next.remove('valueTo');
                  } else {
                    next['valueTo'] = p.valueTo;
                  }
                  setState(() => _picks++);
                  onChanged(next);
                },
              ),
          ]),
          const SizedBox(height: 14),
        ],
        if (isCommunityRatingField(_field)) ...[
          const FilterSectionLabel('Provider'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (key, name) in ratingProviders)
              ChoiceChip(
                label: Text(name),
                selected: (rule['provider'] ?? 'any') == key,
                onSelected: (_) => onChanged({...rule, 'provider': key}),
              ),
          ]),
          const SizedBox(height: 14),
        ],
        Row(children: [
          Expanded(
            child: FilterTextValue(
              initial: _shown(rule['value']),
              label: between ? 'Min' : 'Value',
              number: true,
              suffix: suffix,
              onChanged: (t) => _set('value', t),
            ),
          ),
          if (between) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('to', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
            Expanded(
              child: FilterTextValue(
                initial: _shown(rule['valueTo']),
                label: 'Max',
                number: true,
                suffix: suffix,
                onChanged: (t) => _set('valueTo', t),
              ),
            ),
          ],
        ]),
        if (_field.startsWith('cawpile'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _field == 'cawpileScore' ? 'From 1 to 10, with one decimal place at most' : 'A whole number from 1 to 10',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// A date filter as a short list of ranges, "Last 7 days" through "More
/// than a year ago", with Custom for exact dates or a number of days.
class FilterDateValue extends StatelessWidget {
  const FilterDateValue({super.key, required this.rule, required this.onChanged});
  final Map<String, dynamic> rule;
  final ValueChanged<Map<String, dynamic>> onChanged;

  String get _op => '${rule['operator']}';

  DatePreset? get _preset => datePresets.where((p) => matchesDatePreset(rule, p)).firstOrNull;

  Future<void> _pickDate(BuildContext context, String key) async {
    final current = DateTime.tryParse('${rule[key] ?? ''}');
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1000),
      lastDate: DateTime(2200),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    onChanged({...rule, key: '${picked.year.toString().padLeft(4, '0')}-${two(picked.month)}-${two(picked.day)}'});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final preset = _preset;
    final relative = relativeDayOperators.contains(_op);
    Widget dateButton(String key, String label) => OutlinedButton.icon(
          onPressed: () => _pickDate(context, key),
          icon: const Icon(LucideIcons.calendar, size: 16),
          label: Text('${rule[key] ?? ''}'.isEmpty ? label : '${rule[key]}'),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        for (final p in datePresets)
          ChoiceRow(
            label: p.label,
            selected: preset == p,
            onTap: () => onChanged({...rule, 'operator': p.operator, 'value': p.days}..remove('valueTo')),
          ),
        ChoiceRow(
          label: 'Custom…',
          selected: preset == null,
          onTap: () {
            if (preset != null) onChanged({...rule, 'operator': 'between', 'value': '', 'valueTo': ''});
          },
        ),
        if (preset == null) ...[
          const SizedBox(height: 8),
          if (relative)
            FilterTextValue(
              key: ValueKey('days-$_op'),
              initial: '${rule['value'] ?? ''}',
              label: 'Days',
              number: true,
              suffix: _op == 'moreThanAgo' ? 'days ago' : 'days',
              onChanged: (t) {
                final n = int.tryParse(t.trim());
                final next = Map<String, dynamic>.from(rule);
                if (n == null) {
                  next.remove('value');
                } else {
                  next['value'] = n;
                }
                onChanged(next);
              },
            )
          else if (_op == 'between')
            Row(children: [
              Expanded(child: dateButton('value', 'From')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('to', style: TextStyle(color: cs.onSurfaceVariant)),
              ),
              Expanded(child: dateButton('valueTo', 'To')),
            ])
          else if (_op == 'before' || _op == 'after')
            dateButton('value', 'Date'),
        ],
      ],
    );
  }
}
