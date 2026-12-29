import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../rating/cover_rating_pill.dart';
import '../rating/rating_default.dart';
import 'request_languages.dart';

/// Reads and saves the account settings the website keeps.
abstract class AccountSettingsClient {
  Future<Map<String, dynamic>> load();

  /// Saves only [changes]; the server keeps every other setting.
  Future<void> save(Map<String, dynamic> changes);

  Future<bool> mayRequestBooks();
  Future<String?> requestLanguage();
  Future<void> setRequestLanguage(String? code);
  Future<String> readingSharing();
  Future<void> setReadingSharing(String level);
}

class ApiAccountSettingsClient implements AccountSettingsClient {
  final BookOrbitApiService api;
  const ApiAccountSettingsClient(this.api);

  @override
  Future<Map<String, dynamic>> load() => api.stacksAccountSettings();
  @override
  Future<void> save(Map<String, dynamic> changes) => api.stacksSaveAccountSettings(changes);
  @override
  Future<bool> mayRequestBooks() => api.stacksMayRequestBooks();
  @override
  Future<String?> requestLanguage() => api.stacksRequestLanguage();
  @override
  Future<void> setRequestLanguage(String? code) => api.stacksSetRequestLanguage(code);
  @override
  Future<String> readingSharing() => api.stacksReadingSharing();
  @override
  Future<void> setReadingSharing(String level) => api.stacksSetReadingSharing(level);
}

/// What admins may see of someone's reading, in the website's words.
const readingSharingLevels = {
  'private': ('Private', 'Only you can see your reading statistics.'),
  'summary': ('Share summary', 'Share aggregate habits without book titles, authors, series, or narrators.'),
  'detailed': ('Share detailed insights', 'Also share recent and top books, authors, series, genres, and narrators.'),
};

const _summaryFields = [
  'Reading frequency and active days',
  'Aggregate books started and completed',
  'Format distribution',
  'Broad genre distribution',
  'Aggregate reading trend',
];

const _detailedFields = ['Current, recent, and most-read book titles', 'Top authors', 'Top series', 'Top narrators'];

/// Website settings that belong to the account, so changing one here changes
/// it on the website too. Wording follows the website's own settings pages.
class WebsiteSettingsScreen extends StatefulWidget {
  final AccountSettingsClient client;

  /// Every save the screen starts, so [show] can wait for them.
  final List<Future<void>>? saves;
  const WebsiteSettingsScreen({super.key, required this.client, this.saves});

  static Future<void> open(BuildContext context, BookOrbitApiService api) =>
      show(context, ApiAccountSettingsClient(api));

  /// Finishes once the screen is closed and every save it started is done,
  /// so a screen that refreshes afterwards reads the saved values.
  static Future<void> show(BuildContext context, AccountSettingsClient client) async {
    final saves = <Future<void>>[];
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => WebsiteSettingsScreen(client: client, saves: saves)));
    await Future.wait(saves);
  }

  @override
  State<WebsiteSettingsScreen> createState() => _WebsiteSettingsScreenState();
}

class _WebsiteSettingsScreenState extends State<WebsiteSettingsScreen> {
  Map<String, dynamic>? _settings;
  bool _failed = false;
  final _saving = <String>{};

  bool _mayRequest = false;
  bool _languageLoaded = false;
  String? _language;

  /// Null hides the row: an older server, or it couldn't say.
  String? _sharing;

  AccountSettingsClient get _client => widget.client;

  @override
  void initState() {
    super.initState();
    RatingDefaultPrefs.cawpile.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    RatingDefaultPrefs.cawpile.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  /// CAWPILE as the default needs its switch on, and leaves the scale plain
  /// numbers use as it was.
  void _pickRating(String rating) {
    final cawpile = rating == 'cawpile';
    RatingDefaultPrefs.setCawpile(cawpile);
    if (cawpile) {
      _set('cawpileRatings', true, 'Could not update the CAWPILE setting');
    } else {
      _set('ratingScale', rating, 'Could not change the rating scale');
    }
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final extras = _loadExtras();
    try {
      final settings = await _client.load();
      await extras;
      if (mounted) setState(() => _settings = settings);
    } catch (e) {
      debugPrint('[Stacks] website settings: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// The rows from other parts of the website. Each one that can't load is
  /// left out instead of failing the page.
  Future<void> _loadExtras() async {
    Future<T?> quiet<T>(String what, Future<T> Function() call) async {
      try {
        return await call();
      } catch (e) {
        debugPrint('[Stacks] website settings, $what: $e');
        return null;
      }
    }

    final may = await quiet('requests', _client.mayRequestBooks) ?? false;
    var languageLoaded = false;
    String? language;
    if (may) {
      try {
        language = await _client.requestLanguage();
        languageLoaded = true;
      } catch (e) {
        debugPrint('[Stacks] website settings, request language: $e');
      }
    }
    final sharing = await quiet('sharing', _client.readingSharing);
    if (!mounted) return;
    _mayRequest = may;
    _languageLoaded = languageLoaded;
    _language = language;
    _sharing = readingSharingLevels.containsKey(sharing) ? sharing : null;
  }

  void _failedToast(String message) => showOverlayToast(context, message, icon: Icons.error_outline_rounded);

  Future<void> _track(Future<void> save) {
    widget.saves?.add(save.then((_) {}, onError: (Object _) {}));
    return save;
  }

  /// Shows the new value straight away and puts the old one back if the
  /// server says no.
  Future<void> _set(String key, Object value, String failed) async {
    final settings = _settings;
    if (settings == null || _saving.contains(key) || settings[key] == value) return;
    final before = settings[key];
    setState(() {
      _saving.add(key);
      settings[key] = value;
    });
    try {
      await _track(_client.save({key: value}));
      if (key == 'cawpileRatings') RatingMemory.rememberCawpile(value == true);
    } catch (e) {
      debugPrint('[Stacks] saving $key: $e');
      if (!mounted) return;
      setState(() {
        if (before == null) {
          settings.remove(key);
        } else {
          settings[key] = before;
        }
      });
      _failedToast(failed);
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<void> _pickLanguage() async {
    final picked = await showModalBottomSheet<({String? code})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _LanguageSheet(current: _language),
    );
    if (picked == null || picked.code == _language || !mounted) return;
    final before = _language;
    setState(() {
      _language = picked.code;
      _saving.add('language');
    });
    try {
      await _track(_client.setRequestLanguage(picked.code));
    } catch (e) {
      debugPrint('[Stacks] saving request language: $e');
      if (!mounted) return;
      setState(() => _language = before);
      _failedToast('Could not save the request language');
    } finally {
      if (mounted) setState(() => _saving.remove('language'));
    }
  }

  Future<void> _pickSharing(String level) async {
    final before = _sharing;
    if (before == null || level == before || _saving.contains('sharing')) return;
    if (await _confirmSharing(level) != true || !mounted) return;
    setState(() {
      _sharing = level;
      _saving.add('sharing');
    });
    try {
      await _track(_client.setReadingSharing(level));
    } catch (e) {
      debugPrint('[Stacks] saving reading sharing: $e');
      if (!mounted) return;
      setState(() => _sharing = before);
      _failedToast('Could not change what you share');
    } finally {
      if (mounted) setState(() => _saving.remove('sharing'));
    }
  }

  /// The website asks before sharing starts, saying what admins will see,
  /// and before it stops.
  Future<bool?> _confirmSharing(String level) {
    final stopping = level == 'private';
    final fields = [..._summaryFields, if (level == 'detailed') ..._detailedFields];
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(stopping ? 'Stop sharing reading insights?' : 'Turn on ${readingSharingLevels[level]!.$1}?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stopping)
                const Text(
                  'Administrator access will be blocked immediately. '
                  'Existing access records remain in your history.',
                )
              else ...[
                const Text('Administrators with permission will be able to see the following information.'),
                const SizedBox(height: 8),
                for (final f in fields) Text('•  $f'),
                const SizedBox(height: 8),
                const Text('Each administrator profile view is recorded and appears in your access history.'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(stopping ? 'Stop sharing' : 'Share')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final cs = Theme.of(context).colorScheme;
    final showRequests = settings?['showBookRequests'] != false;
    return Scaffold(
      appBar: AppBar(title: const Text('Website settings')),
      body: settings == null
          ? Center(
              child: _failed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load your website settings'),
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
                  'These belong to your account, so a change here also changes the website.',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                const _GroupLabel('Ratings'),
                _SettingsCard(
                  children: [
                    _DefaultRatingRow(
                      ten: settings['ratingScale'] == 'ten',
                      cawpile: RatingDefaultPrefs.cawpile.value && settings['cawpileRatings'] == true,
                      busy: _saving.contains('ratingScale') || _saving.contains('cawpileRatings'),
                      onPick: _pickRating,
                    ),
                    _SwitchRow(
                      title: 'Rate with CAWPILE',
                      hint:
                          'Score a book on seven counts out of 10 and let the website set the stars. '
                          'Turning it off keeps scores you already saved.',
                      value: settings['cawpileRatings'] == true,
                      busy: _saving.contains('cawpileRatings'),
                      onChanged: (on) => _set('cawpileRatings', on, 'Could not update the CAWPILE setting'),
                    ),
                  ],
                ),
                if (_mayRequest) ...[
                  const SizedBox(height: 24),
                  const _GroupLabel('Book requests'),
                  _SettingsCard(
                    children: [
                      _SwitchRow(
                        title: 'Show Book Requests',
                        hint:
                            'Show request pages, prompts, and settings in this account. '
                            'Existing requests keep running when hidden.',
                        value: showRequests,
                        busy: _saving.contains('showBookRequests'),
                        onChanged: (on) => _set('showBookRequests', on, 'Could not update Book Requests visibility'),
                      ),
                      if (showRequests && _languageLoaded)
                        ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          enabled: !_saving.contains('language'),
                          title: Text('Request language', style: Theme.of(context).textTheme.titleSmall),
                          subtitle: Text(
                            _language == null
                                ? 'Not set: a request takes the language of the edition you pick'
                                : 'New requests ask for books in ${requestLanguageName(_language!)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _language == null ? 'Any' : requestLanguageName(_language!),
                                style: TextStyle(color: cs.onSurfaceVariant),
                              ),
                              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                            ],
                          ),
                          onTap: _pickLanguage,
                        ),
                    ],
                  ),
                ],
                if (_sharing != null) ...[
                  const SizedBox(height: 24),
                  const _GroupLabel('Privacy & sharing'),
                  _SettingsCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Text(
                          'Control whether administrators can see an identifiable summary of your reading activity.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                      RadioGroup<String>(
                        groupValue: _sharing,
                        onChanged: (v) {
                          if (v != null && !_saving.contains('sharing')) _pickSharing(v);
                        },
                        child: Column(
                          children: [
                            for (final e in readingSharingLevels.entries)
                              RadioListTile<String>(
                                value: e.key,
                                enabled: !_saving.contains('sharing'),
                                title: Text(e.value.$1),
                                subtitle: Text(e.value.$2),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _LanguageSheet extends StatelessWidget {
  final String? current;
  const _LanguageSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final names = requestLanguageNames.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    Widget row(String? code, String label, {String? hint}) => ListTile(
      title: Text(label),
      subtitle: hint == null ? null : Text(hint),
      trailing: code == current ? Icon(Icons.check_rounded, color: cs.primary) : null,
      onTap: () => Navigator.pop(context, (code: code)),
    );
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Request language', style: TextStyle(fontFamily: stacksTitleFont, fontSize: 18, fontWeight: FontWeight.w600)),
          ),
          row(null, 'Any language', hint: 'Take the language of the edition you pick'),
          const Divider(height: 1),
          for (final e in names) row(e.key, e.value),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String text;
  const _GroupLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.4)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _DefaultRatingRow extends StatelessWidget {
  /// Plain numbers are out of 10 rather than 5 stars.
  final bool ten;
  final bool cawpile;
  final bool busy;
  final ValueChanged<String> onPick;
  const _DefaultRatingRow({required this.ten, required this.cawpile, required this.busy, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Default rating', style: tt.titleSmall),
          const SizedBox(height: 2),
          Text(
            cawpile
                ? 'Rate in this app opens your seven scores. Plain numbers stay out of ${ten ? 10 : 5}.'
                : 'How you see and give ratings. Switching keeps the ones you have: 4 stars shows as 8 out of 10.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'five', label: _ScaleLabel('5 stars', 'Like 4.25')),
                ButtonSegment(value: 'ten', label: _ScaleLabel('10 points', 'Like 8.5')),
                ButtonSegment(value: 'cawpile', label: _ScaleLabel('CAWPILE', 'Seven scores')),
              ],
              style: SegmentedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
              selected: {cawpile ? 'cawpile' : ten ? 'ten' : 'five'},
              onSelectionChanged: busy ? null : (picked) => onPick(picked.first),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScaleLabel extends StatelessWidget {
  final String label;
  final String hint;
  const _ScaleLabel(this.label, this.hint);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, maxLines: 1, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        Text(hint, maxLines: 1, style: const TextStyle(fontSize: 11)),
      ],
    ),
  );
}

class _SwitchRow extends StatelessWidget {
  final String title;
  final String hint;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({
    required this.title,
    required this.hint,
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
    title: Text(title, style: Theme.of(context).textTheme.titleSmall),
    subtitle: Text(hint),
    value: value,
    onChanged: busy ? null : onChanged,
  );
}
