import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../releases/new_releases.dart';
import 'discover_env.dart';
import 'discover_following.dart';
import 'discover_hidden.dart';
import 'discover_store.dart';
import 'discover_tabs.dart';

enum DiscoverSection {
  soon('Coming soon'),
  following('Following'),
  hidden('Requested and hidden');

  final String label;
  const DiscoverSection(this.label);
}

/// Discover's settings: how Coming soon works, who is followed, and what was
/// requested or hidden from Discover.
class DiscoverSettingsScreen extends StatefulWidget {
  final DiscoverEnv env;
  final DiscoverSection? section;
  const DiscoverSettingsScreen({super.key, required this.env, this.section});

  @override
  State<DiscoverSettingsScreen> createState() => _DiscoverSettingsScreenState();
}

class _DiscoverSettingsScreenState extends State<DiscoverSettingsScreen> {
  DiscoverStore get _store => widget.env.store;

  late final List<DiscoverSection> _sections = [
    if (_store.access?.releases == true) ...[DiscoverSection.soon, DiscoverSection.following],
    DiscoverSection.hidden,
  ];
  late DiscoverSection _section = _sections.contains(widget.section) ? widget.section! : _sections.first;

  @override
  void initState() {
    super.initState();
    if (_sections.length > 1 && (_store.overview == null || _store.overviewFailed) && !_store.overviewLoading) {
      unawaited(_store.loadOverview());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: _store,
            builder: (context, _) => Column(children: [
              const DiscoverHeader(title: 'Discover settings'),
              if (_sections.length > 1)
                LineTabs(
                  labels: [for (final s in _sections) s.label],
                  selected: _sections.indexOf(_section),
                  onSelect: (i) => setState(() => _section = _sections[i]),
                ),
              Expanded(
                child: switch (_section) {
                  DiscoverSection.soon => _SoonSettings(env: widget.env),
                  DiscoverSection.following => FollowingSettings(store: _store),
                  DiscoverSection.hidden => HiddenSettings(env: widget.env),
                },
              ),
            ]),
          ),
        ),
      );
}

/// A heading over a group of settings.
class SettingsTitle extends StatelessWidget {
  final String text;
  final Widget? end;
  const SettingsTitle(this.text, {super.key, this.end});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(children: [
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: Theme.of(context).textTheme.sectionTitle?.copyWith(fontSize: 18)),
            ),
          ),
          ?end,
        ]),
      );
}

/// Rows in one card with a hairline between them.
class SettingsCard extends StatelessWidget {
  final List<Widget> rows;
  const SettingsCard(this.rows, {super.key});

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08)),
            r,
          ],
        ]),
      );
}

class _SoonSettings extends StatefulWidget {
  final DiscoverEnv env;
  const _SoonSettings({required this.env});

  @override
  State<_SoonSettings> createState() => _SoonSettingsState();
}

class _SoonSettingsState extends State<_SoonSettings> {
  DiscoverStore get _store => widget.env.store;

  /// What was picked here, which the server has unless saving it fails.
  int? _days;
  String? _delivery;
  bool _saving = false;

  Future<void> _save(Map<String, dynamic> change, {int? days, String? delivery}) async {
    final before = (_days, _delivery);
    setState(() {
      _saving = true;
      _days = days ?? _days;
      _delivery = delivery ?? _delivery;
    });
    try {
      await _store.client.releases.saveSettings(change);
      unawaited(_store.loadOverview());
    } catch (e) {
      debugPrint('[Stacks] coming soon settings: $e');
      if (mounted) {
        _days = before.$1;
        _delivery = before.$2;
        showOverlayToast(context, "Couldn't save that setting", icon: Icons.error_outline_rounded);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _pickDays(int d) {
    if (_saving) return;
    _save({'retentionDays': d}, days: d);
  }

  void _pickDelivery(String? v) {
    if (v == null || _saving) return;
    _save({'delivery': v == 'default' ? null : v}, delivery: v);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final o = _store.overview;
    if (o == null) {
      return _store.overviewFailed
          ? DiscoverFailed(text: "Couldn't load these settings", onRetry: () => unawaited(_store.loadOverview()))
          : const Center(child: CircularProgressIndicator());
    }
    final days = _days ?? o.retentionDays;
    Widget option(String value, String label) => RadioListTile<String>(
        dense: true, value: value, title: Text(label, style: const TextStyle(fontSize: 14.5, height: 1.3)));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 36), children: [
      const SettingsTitle('Keep released books listed for'),
      const SizedBox(height: 4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final d in {...releaseRetentionDays, days}.toList()..sort())
          ChoiceChip(
              label: Text('$d days'), selected: days == d, showCheckmark: false, onSelected: (_) => _pickDays(d)),
      ]),
      const SizedBox(height: 22),
      const SettingsTitle('When a new book is found'),
      const SizedBox(height: 4),
      RadioGroup<String>(
        groupValue: _delivery ?? o.delivery ?? 'default',
        onChanged: _pickDelivery,
        child: SettingsCard([
          option('default', 'Server default: ${releaseDeliveries[o.serverDelivery] ?? o.serverDelivery}'),
          for (final e in releaseDeliveries.entries) option(e.key, e.value),
        ]),
      ),
      if (o.lastCheckedAt case final at?)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
          child: Text(lastCheckedLabel(at.toLocal(), widget.env.today),
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ),
    ]);
  }
}
