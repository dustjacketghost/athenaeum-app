import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/bookorbit_admin.dart';
import '../../widgets/bookorbit_pickers.dart' show BoSection;
import '../../widgets/overlay_toast.dart';
import 'ai_allowance_section.dart' show formatAiDollars, parseAiDollars;

/// Reads and saves the server's AI settings (website Settings > AI).
abstract class AiSettingsClient {
  Future<Map<String, dynamic>> load();
  Future<Map<String, dynamic>> setFeature(String feature, Map<String, dynamic> changes);
  Future<Map<String, dynamic>> setServerBudget(double? dollars);
}

class ApiAiSettingsClient implements AiSettingsClient {
  final BookOrbitApiService api;
  const ApiAiSettingsClient(this.api);

  @override
  Future<Map<String, dynamic>> load() => api.stacksAdminAiSettings();
  @override
  Future<Map<String, dynamic>> setFeature(String feature, Map<String, dynamic> changes) =>
      api.stacksAdminSetAiFeature(feature, changes);
  @override
  Future<Map<String, dynamic>> setServerBudget(double? dollars) => api.stacksAdminSetAiBudget(dollars);
}

/// The website's largest monthly budget, in dollars.
const _maxBudget = 1000000;

/// Each feature's name, what it sends, and the website's privacy wording,
/// asked the first time the feature is turned on.
const aiFeatureText = {
  'story-guides': (
    'Story guides',
    'sends whole book text',
    'The whole text of each book built is sent to the provider you chose. '
        "Readers' accounts, reading positions and notes are not.",
  ),
  'vision-scan': (
    'Photo scans',
    'sends photos',
    'Photos readers take of covers and shelves in the iOS app are sent to the provider you chose, '
        "without location or camera details. Readers' accounts, reading positions and notes are not.",
  ),
  'reading-help': (
    'Reading help',
    'sends passages',
    "Passages from before each reader's place, and the words they ask about, are sent to the provider "
        "you chose. Whole books, readers' accounts, reading positions and notes are not.",
  ),
  'scene-skip': (
    'Scene skip',
    'sends whole book text',
    'The whole text of each book scanned is sent to the provider you chose, to find its sex scenes. '
        "Readers' accounts, reading positions and notes are not.",
  ),
};

/// Turn the website's AI features on or off and set their monthly limits.
/// Models, providers and keys stay on the website.
class AiSettingsScreen extends StatefulWidget {
  final AiSettingsClient? client;
  const AiSettingsScreen({super.key, this.client});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  late final AiSettingsClient? _client = widget.client ?? _fromContext();
  Map<String, dynamic>? _settings;
  bool _failed = false;
  String? _busy;

  AiSettingsClient? _fromContext() {
    final api = context.read<AuthProvider>().apiService;
    return api is BookOrbitApiService ? ApiAiSettingsClient(api) : null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = _client;
    if (client == null) return;
    setState(() => _failed = false);
    try {
      final settings = await client.load();
      if (mounted) setState(() => _settings = settings);
    } catch (e) {
      debugPrint('[Stacks] AI settings: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _run(String what, Future<Map<String, dynamic>> Function() call, String failed) async {
    setState(() => _busy = what);
    try {
      final settings = await call();
      if (mounted) setState(() => _settings = settings);
    } catch (e) {
      debugPrint('[Stacks] AI settings $what: $e');
      if (!mounted) return;
      final reason = e is BookOrbitAdminError && e.message != null ? '$failed ${e.message}' : failed;
      showOverlayToast(context, reason, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _toggle(Map<String, dynamic> feature, bool on) async {
    final id = '${feature['id']}';
    final text = aiFeatureText[id];
    final changes = <String, dynamic>{'enabled': on};
    if (on && feature['privacy'] == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Turn on ${text?.$1 ?? id}?'),
          content: Text(text?.$3 ?? 'Book text is sent to the provider you chose.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Turn on')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      changes['confirmPrivacy'] = true;
    }
    await _run(id, () => _client!.setFeature(id, changes), "Couldn't save the feature.");
  }

  /// Asks for a dollar amount; the record's `value` is null for an empty
  /// box. Null back means cancelled.
  /// Asks for a dollar amount; the record's `value` is null for an empty
  /// box. Null back means cancelled.
  Future<({double? value})?> _askDollars(String title, double? current, String emptyMeans) =>
      showDialog<({double? value})>(
        context: context,
        builder: (_) => _DollarsDialog(title: title, current: current, emptyMeans: emptyMeans),
      );

  Future<void> _editFeatureLimit(Map<String, dynamic> feature) async {
    final id = '${feature['id']}';
    final current = ((feature['settings'] as Map?)?['monthlyBudget'] as num?)?.toDouble();
    final picked = await _askDollars(
      '${aiFeatureText[id]?.$1 ?? id}: monthly limit',
      current,
      'Empty to share the server limit.',
    );
    if (picked == null || picked.value == current || !mounted) return;
    await _run(id, () => _client!.setFeature(id, {'monthlyBudget': picked.value}), "Couldn't save the feature.");
  }

  Future<void> _editServerBudget(double? current) async {
    final picked = await _askDollars('Whole server: monthly limit', current, 'Empty for no limit.');
    if (picked == null || picked.value == current || !mounted) return;
    await _run('budget', () => _client!.setServerBudget(picked.value), "Couldn't save the spending limit.");
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final settings = _settings;
    final features = [
      for (final f in (settings?['features'] as List? ?? const []))
        if (f is Map) Map<String, dynamic>.from(f),
    ];
    final serverBudget = ((settings?['budget'] as Map?)?['monthlyBudget'] as num?)?.toDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('AI')),
      body: settings == null
          ? Center(
              child: _failed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text("Couldn't load the AI settings."),
                        const SizedBox(height: 8),
                        TextButton(onPressed: _load, child: const Text('Try again')),
                      ],
                    )
                  : const CircularProgressIndicator(),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  'Turning a feature off stops new work and pauses running builds. What it already built stays '
                  'available. Models, providers and keys are set on the website.',
                  style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                BoSection(
                  title: 'Features',
                  children: [
                    _Inked([for (final f in features) _featureRows(f, serverBudget)]),
                  ],
                ),
                BoSection(
                  title: 'Spending',
                  children: [
                    _Inked([
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                        enabled: _busy == null,
                        title: const Text('Whole server'),
                        subtitle: const Text('Every feature, test and Try it'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(serverBudget == null ? 'No limit' : '${formatAiDollars(serverBudget)} a month'),
                            Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                          ],
                        ),
                        onTap: () => _editServerBudget(serverBudget),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                        child: Text(
                          "Months run in the server's time zone. At 100% new requests stop and builds pause until "
                          'the limit is raised or the month turns.',
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                    ]),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _featureRows(Map<String, dynamic> feature, double? serverBudget) {
    final cs = Theme.of(context).colorScheme;
    final id = '${feature['id']}';
    final text = aiFeatureText[id];
    final s = feature['settings'] as Map? ?? const {};
    final on = s['enabled'] == true;
    final limit = (s['monthlyBudget'] as num?)?.toDouble();
    final missing = [for (final m in (feature['missingSlots'] as List? ?? const [])) '$m'];
    final busy = _busy != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(text?.$1 ?? id, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(text?.$2 ?? ''),
          value: on,
          onChanged: busy ? null : (v) => _toggle(feature, v),
        ),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text(
              missing.length == 1
                  ? "Can't run until the ${missing.first} slot has a model. Choose one on the website."
                  : "Can't run until the ${missing.join(' and ')} slots have models. Choose them on the website.",
              style: TextStyle(fontSize: 12, color: cs.error),
            ),
          ),
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          enabled: !busy,
          title: const Text('Monthly limit'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                limit == null
                    ? (serverBudget == null
                          ? "Shares the server's"
                          : "Shares the server's ${formatAiDollars(serverBudget)}")
                    : '${formatAiDollars(limit)} a month',
              ),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
            ],
          ),
          onTap: () => _editFeatureLimit(feature),
        ),
        Divider(height: 8, color: cs.outlineVariant.withValues(alpha: 0.3)),
      ],
    );
  }
}

/// Rows on a card's colour, on a see-through Material so their ink shows.
class _Inked extends StatelessWidget {
  final List<Widget> children;
  const _Inked(this.children);

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );
}

String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

class _DollarsDialog extends StatefulWidget {
  final String title;
  final double? current;
  final String emptyMeans;
  const _DollarsDialog({required this.title, required this.current, required this.emptyMeans});

  @override
  State<_DollarsDialog> createState() => _DollarsDialogState();
}

class _DollarsDialogState extends State<_DollarsDialog> {
  late final _input = TextEditingController(text: widget.current == null ? '' : _plain(widget.current!));

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _save() {
    final parsed = parseAiDollars(_input.text, max: _maxBudget);
    if (parsed != false) Navigator.pop(context, (value: parsed as double?));
  }

  @override
  Widget build(BuildContext context) {
    final parsed = parseAiDollars(_input.text, max: _maxBudget);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _input,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Monthly limit (\$)',
          prefixText: '\$ ',
          helperText: widget.emptyMeans,
          errorText: parsed == false ? 'Enter an amount in dollars up to $_maxBudget, or leave it empty.' : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: parsed == false ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
