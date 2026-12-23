import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../widgets/overlay_toast.dart';
import 'fork_permissions.dart';

/// Reads and saves one person's monthly AI limit.
abstract class AiAllowanceClient {
  Future<Map<String, dynamic>> load(int userId);

  /// Null clears the saved limit, which puts the person back at $0.
  Future<Map<String, dynamic>> save(int userId, double? dollars);
}

class ApiAiAllowanceClient implements AiAllowanceClient {
  final BookOrbitApiService api;
  const ApiAiAllowanceClient(this.api);

  @override
  Future<Map<String, dynamic>> load(int userId) => api.stacksAdminAiAllowance(userId);
  @override
  Future<Map<String, dynamic>> save(int userId, double? dollars) => api.stacksAdminSetAiAllowance(userId, dollars);
}

/// The website's largest monthly AI limit, in dollars.
const aiAllowanceMaxDollars = 10000;

/// Dollars typed by an admin: empty for none, otherwise 0 to the maximum in
/// cents. Returns false for anything else.
Object? parseAiDollars(String text, {num max = aiAllowanceMaxDollars}) {
  final raw = text.trim();
  if (raw.isEmpty) return null;
  final t = raw.replaceFirst(RegExp(r'^\$\s*'), '');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return false;
  final value = double.parse(t);
  return value > max ? false : value;
}

/// Money as the website shows it: cents, or "under $0.01" for a little.
String formatAiDollars(double dollars) {
  if (dollars > 0 && dollars < 0.01) return 'under \$0.01';
  return '\$${dollars.toStringAsFixed(2)}';
}

/// The website's "Monthly AI limit" card on a person's page: what they spent
/// this month and the limit, which an admin can change here.
class AiAllowanceSection extends StatefulWidget {
  final int userId;
  final AiAllowanceClient client;

  /// The person's permissions as they stand in the editor, for the $0
  /// warning when an AI feature is on.
  final Set<String> permissions;

  const AiAllowanceSection({super.key, required this.userId, required this.client, required this.permissions});

  @override
  State<AiAllowanceSection> createState() => _AiAllowanceSectionState();
}

class _AiAllowanceSectionState extends State<AiAllowanceSection> {
  final _input = TextEditingController();
  Map<String, dynamic>? _state;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      _show(await widget.client.load(widget.userId));
    } catch (e) {
      debugPrint('[Stacks] AI limit for ${widget.userId}: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _show(Map<String, dynamic> state) {
    if (!mounted) return;
    final limit = (state['monthlyLimit'] as num?)?.toDouble();
    setState(() => _state = state);
    _input.text = limit == null ? '' : _plain(limit);
  }

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double? get _saved => (_state?['monthlyLimit'] as num?)?.toDouble();

  Future<void> _save() async {
    final parsed = parseAiDollars(_input.text);
    if (parsed == false) return;
    setState(() => _saving = true);
    try {
      _show(await widget.client.save(widget.userId, parsed as double?));
    } catch (e) {
      debugPrint('[Stacks] saving AI limit for ${widget.userId}: $e');
      if (mounted) {
        showOverlayToast(context, 'The AI limit could not be saved.', icon: Icons.error_outline_rounded);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final state = _state;
    if (state == null) {
      return Padding(
        padding: const EdgeInsets.all(4),
        child: _failed
            ? Row(
                children: [
                  const Expanded(child: Text('The AI limit could not be loaded.')),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
              )
            : const LinearProgressIndicator(),
      );
    }
    if (state['exempt'] == true) {
      return Padding(
        padding: const EdgeInsets.all(4),
        child: Text('Superusers are never limited.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      );
    }
    final spent = ((state['spentMicros'] as num?) ?? 0) / 1e6;
    final saved = _saved;
    final parsed = parseAiDollars(_input.text);
    final invalid = parsed == false;
    final dirty = !invalid && parsed != saved;
    final zero = saved == 0 && widget.permissions.any(stacksAiPermissions.contains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  saved == null
                      ? 'Spent this month: ${formatAiDollars(spent)}'
                      : 'Spent this month: ${formatAiDollars(spent)} of ${formatAiDollars(saved)}',
                  style: tt.bodyMedium,
                ),
              ),
              if (state['usedUp'] == true && saved != 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    'USED UP',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onErrorContainer),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Monthly AI limit in dollars',
                  hintText: '0',
                  prefixText: '\$ ',
                  suffixText: 'per month',
                  errorText: invalid ? 'Enter an amount in dollars, such as 2 or 5.50.' : null,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FilledButton(
                onPressed: dirty && !_saving ? _save : null,
                child: Text(_saving ? 'Saving...' : 'Save limit'),
              ),
            ),
          ],
        ),
        if (zero) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'AI features are switched on for this person, but their limit is \$0, '
              'so AI will not run for them until you raise it.',
              style: tt.bodySmall?.copyWith(color: cs.error),
            ),
          ),
        ],
        const SizedBox(height: 6),
      ],
    );
  }
}
