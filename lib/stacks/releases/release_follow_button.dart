import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/overlay_toast.dart';
import '../site_icons.dart';

/// Bumped whenever a follow changes anywhere in the app (this button, the
/// series pop-up), so every Follow button on screen looks again.
final releaseFollowsChanged = ValueNotifier<int>(0);

/// The New Releases follow calls the button makes, so it can be tried with made-up answers.
abstract class ReleaseFollowClient {
  Future<bool> allowed();

  /// The follow's id, or null when this name isn't followed.
  Future<int?> find(String kind, String name);
  Future<int> follow(String kind, String name, {int? authorId, int? seriesId});
  Future<void> unfollow(int followId);
}

class BookOrbitReleaseFollowClient implements ReleaseFollowClient {
  final BookOrbitApiService api;
  const BookOrbitReleaseFollowClient(this.api);

  @override
  Future<bool> allowed() => api.stacksNewReleasesAvailable();
  @override
  Future<int?> find(String kind, String name) async => ((await api.stacksFindFollow(kind, name))?['id'] as num?)?.toInt();
  @override
  Future<int> follow(String kind, String name, {int? authorId, int? seriesId}) async =>
      ((await api.stacksFollow(kind, name, authorId: authorId, seriesId: seriesId))['id'] as num).toInt();
  @override
  Future<void> unfollow(int followId) => api.stacksUnfollowRelease(followId);
}

/// The website's Follow button for an author or series page: follows the
/// name for New Releases, and shows "Following" once it is. Shows nothing on
/// Audiobookshelf or without New Releases access.
class ReleaseFollowButton extends StatefulWidget {
  /// `author` or `series`.
  final String kind;
  final String name;

  /// The app's id for the author or series. BookOrbit's are numbers; others are left out.
  final String? id;

  /// The color the button takes while following. The theme's primary when null.
  final Color? accent;

  /// Space around the button, left out while it is hidden.
  final EdgeInsetsGeometry padding;

  /// Where the button sits in a wider space. Null takes the space it is given.
  final AlignmentGeometry? alignment;

  /// Null reads the signed-in server.
  final ReleaseFollowClient? client;

  const ReleaseFollowButton({
    super.key,
    required this.kind,
    required this.name,
    this.id,
    this.accent,
    this.padding = EdgeInsets.zero,
    this.alignment,
    this.client,
  });

  @override
  State<ReleaseFollowButton> createState() => _ReleaseFollowButtonState();
}

class _ReleaseFollowButtonState extends State<ReleaseFollowButton> {
  ReleaseFollowClient? _client;
  bool _known = false;
  int? _followId;
  bool _busy = false;

  /// Only the newest lookup may change the button, so a slow one can't undo a newer name's.
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? _serverClient();
    releaseFollowsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    releaseFollowsChanged.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(ReleaseFollowButton old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name || old.kind != widget.kind) _load();
  }

  ReleaseFollowClient? _serverClient() {
    final api = context.read<AuthProvider>().apiService;
    return api is BookOrbitApiService ? BookOrbitReleaseFollowClient(api) : null;
  }

  String get _name => widget.name.trim();

  Future<void> _load() async {
    final gen = ++_gen;
    final client = _client;
    if (client == null || _name.isEmpty) {
      if (_known) setState(() => _known = false);
      return;
    }
    try {
      if (!await client.allowed()) {
        if (mounted && gen == _gen && _known) setState(() => _known = false);
        return;
      }
      final id = await client.find(widget.kind, _name);
      if (!mounted || gen != _gen) return;
      setState(() {
        _followId = id;
        _known = true;
      });
    } catch (e) {
      debugPrint('[Stacks] ${widget.kind} follow: $e');
      if (mounted && gen == _gen) setState(() => _known = false);
    }
  }

  Future<void> _toggle() async {
    final client = _client;
    if (client == null || _busy) return;
    final name = _name;
    final id = int.tryParse(widget.id ?? '');
    setState(() => _busy = true);
    try {
      if (_followId != null) {
        await client.unfollow(_followId!);
        _followId = null;
        _toast('Stopped following $name', LucideIcons.bellOff);
      } else {
        _followId = await client.follow(widget.kind, name,
            authorId: widget.kind == 'author' ? id : null, seriesId: widget.kind == 'series' ? id : null);
        _toast('Following $name for new releases', LucideIcons.bellRing);
      }
      releaseFollowsChanged.value++;
    } catch (e) {
      debugPrint('[Stacks] ${widget.kind} follow toggle: $e');
      _toast(_followId != null ? "Couldn't unfollow." : "Couldn't follow.", SiteIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// An overlay toast, not a snackbar: the button sits in a modal sheet, above the page's Scaffold.
  void _toast(String text, IconData icon) {
    if (mounted) showOverlayToast(context, text, icon: icon);
  }

  @override
  Widget build(BuildContext context) {
    if (!_known) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final following = _followId != null;
    final accent = widget.accent ?? cs.primary;
    final color = following ? accent : cs.onSurfaceVariant;
    final hint = following
        ? 'Stop following $_name'
        : widget.kind == 'author'
            ? 'Follow $_name to hear about their new books'
            : 'Follow $_name to hear about new books in it';
    Widget button = Tooltip(
      message: hint,
      child: Semantics(
        button: true,
        toggled: following,
        child: Material(
          key: ValueKey('${widget.kind}-follow'),
          color: following ? accent.withValues(alpha: 0.14) : cs.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : _toggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_busy)
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color))
                else
                  Icon(following ? LucideIcons.bellRing : LucideIcons.bellPlus, size: 16, color: color),
                const SizedBox(width: 6),
                Text(following ? 'Following' : 'Follow',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color)),
              ]),
            ),
          ),
        ),
      ),
    );
    button = Padding(padding: widget.padding, child: button);
    final alignment = widget.alignment;
    return alignment == null ? button : Align(alignment: alignment, child: button);
  }
}
