// Athenaeum: the menu button in Home's title row and the list that drops down
// from it. Which entries it lists is chosen in Customize Home's Menu tab.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../screens/achievements_screen.dart';
import '../../screens/book_requests_screen.dart';
import '../../screens/bookmarks_screen.dart';
import '../../screens/downloads_screen.dart';
import '../../services/api_service.dart';
import '../../utils/app_platform.dart';
import '../../widgets/home_customize_sheet.dart';
import '../../widgets/library_picker_sheet.dart';
import '../book_dock/book_dock_screen.dart';
import '../book_dock/book_dock_waiting.dart';
import '../book_dock/book_dock_waiting_builder.dart' show bookDockWaitingText;
import '../layout/header_pill.dart';
import '../releases/new_releases_hold.dart';
import '../timeline/timeline_screen.dart';
import '../year_review/year_review_screen.dart' show YearReviewScreen;
import 'dashboard_view.dart' show DashboardSource, stacksHomeScope;
import 'home_menu_prefs.dart';
import 'pick_for_me_button.dart' show showPickForMeSheet;

/// What the server says about the account, asked ahead of the menu opening so
/// its rows don't pop in one by one.
class HomeMenuStatus extends ChangeNotifier {
  ApiService? _api;
  bool canRequest = false;
  bool newReleases = false;
  bool timeline = false;
  bool achievements = true;
  int? openRequests;

  Future<void> follow(ApiService? api) async {
    if (identical(api, _api)) return;
    _api = api;
    canRequest = newReleases = timeline = false;
    achievements = true;
    openRequests = null;
    await _askAccess(api);
  }

  /// Asked each time the menu opens, as both can have changed since.
  Future<void> refresh() async {
    final api = _api;
    await _askAccess(api);
    if (api is! BookOrbitApiService || !canRequest) return;
    final count = await api.stacksOpenRequestCount();
    if (count == null || !identical(api, _api)) return;
    openRequests = count;
    _changed();
  }

  Future<void> _askAccess(ApiService? api) async {
    if (api is! BookOrbitApiService) return;
    // Off by default in the menu, so mostly not worth a question.
    final wantsAchievements = HomeMenuPrefs.instance.visible.contains(HomeMenuEntry.achievements);
    final (requests, releases, hasTimeline, awards) = await (
      api.bookRequestAccess(),
      api.stacksNewReleasesAvailable(),
      api.stacksTimelineAvailable(),
      wantsAchievements ? api.achievementsEnabled() : Future.value(null),
    ).wait;
    if (!identical(api, _api)) return;
    canRequest = requests.canRequest;
    newReleases = releases;
    timeline = hasTimeline;
    achievements = awards != false;
    _changed();
    unawaited(BookDockWaiting.refresh(api));
  }

  bool _gone = false;
  void _changed() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The entries that can be used right now, in the chosen order.
List<HomeMenuEntry> homeMenuEntries({
  required List<HomeMenuEntry> chosen,
  required bool website,
  required bool offline,
  required bool podcasts,
  required bool severalLibraries,
  required bool canRequest,
  required bool bookDock,
  required bool timeline,
  required bool newReleases,
  required bool achievements,
  required bool downloads,
}) =>
    [
      for (final e in chosen)
        if (switch (e) {
          HomeMenuEntry.library => severalLibraries,
          HomeMenuEntry.bookRequests => canRequest && !offline,
          HomeMenuEntry.bookDock => bookDock && !offline,
          HomeMenuEntry.timeline => timeline && !offline,
          HomeMenuEntry.newReleases => newReleases && !offline,
          HomeMenuEntry.pickForMe => website && !offline && !podcasts,
          HomeMenuEntry.downloads => downloads,
          HomeMenuEntry.bookmarks => true,
          HomeMenuEntry.achievements => achievements && website && !offline,
          HomeMenuEntry.yearInReview => website && !offline,
          HomeMenuEntry.goOffline => downloads && !offline,
        })
          e,
    ];

class HomeMenuButton extends StatefulWidget {
  final VoidCallback onGoOffline;
  const HomeMenuButton({super.key, required this.onGoOffline});

  @override
  State<HomeMenuButton> createState() => _HomeMenuButtonState();
}

class _HomeMenuButtonState extends State<HomeMenuButton> {
  final _status = HomeMenuStatus();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    unawaited(_status.follow(auth.apiService));
    final scope = stacksHomeScope(auth);
    if (scope != null) unawaited(HomeMenuPrefs.instance.load(scope));
  }

  @override
  void dispose() {
    _status.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    unawaited(_status.refresh());
    final box = context.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()! as RenderBox;
    final below = box.localToGlobal(Offset(0, box.size.height), ancestor: overlay).dy + 8;
    final action = await showDialog<VoidCallback>(
      context: context,
      barrierColor: Colors.black38,
      useSafeArea: false,
      builder: (_) => _HomeMenuCard(top: below, status: _status, actions: _actions()),
    );
    if (mounted) action?.call();
  }

  _HomeMenuActions _actions() {
    final auth = context.read<AuthProvider>();
    final api = auth.apiService;
    void push(Widget page) => unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)));
    return (
      open: (entry) {
        switch (entry) {
          case HomeMenuEntry.library:
            unawaited(showLibraryPickerSheet(context, context.read<LibraryProvider>()));
          case HomeMenuEntry.bookRequests:
            unawaited(BookRequestsScreen.open(context, openList: true));
          case HomeMenuEntry.bookDock:
            unawaited(BookDockScreen.open(context));
          case HomeMenuEntry.timeline:
            unawaited(TimelineScreen.open(context));
          case HomeMenuEntry.newReleases:
            StacksNewReleasesHold.open(context, api);
          case HomeMenuEntry.pickForMe:
            if (api is! BookOrbitApiService) return;
            unawaited(showPickForMeSheet(context, DashboardSource.of(api, cacheScope: stacksHomeScope(auth))));
          case HomeMenuEntry.downloads:
            push(const DownloadsScreen());
          case HomeMenuEntry.bookmarks:
            push(const BookmarksScreen());
          case HomeMenuEntry.achievements:
            unawaited(AchievementsScreen.open(context));
          case HomeMenuEntry.yearInReview:
            if (api is BookOrbitApiService) unawaited(YearReviewScreen.open(context, api));
          case HomeMenuEntry.goOffline:
            widget.onGoOffline();
        }
      },
      newRequest: () => unawaited(BookRequestsScreen.open(context)),
      customize: () => HomeCustomizeSheet.show(context),
    );
  }

  @override
  Widget build(BuildContext context) => HeaderPill(
        key: const Key('home-menu'),
        tooltip: 'Menu',
        onTap: _open,
        child: const Icon(Icons.menu_rounded),
      );
}

typedef _HomeMenuActions = ({
  void Function(HomeMenuEntry entry) open,
  VoidCallback newRequest,
  VoidCallback customize,
});

/// Closes with what to do next, so it runs once the menu is gone.
class _HomeMenuCard extends StatelessWidget {
  final double top;
  final HomeMenuStatus status;
  final _HomeMenuActions actions;
  const _HomeMenuCard({required this.top, required this.status, required this.actions});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lib = context.watch<LibraryProvider>();
    final website = context.watch<AuthProvider>().isBookOrbit;
    final safe = MediaQuery.paddingOf(context);
    final radius = BorderRadius.circular(18);

    final libraries = lib.libraries.whereType<Map>();
    final selected = libraries.where((l) => l['id'] == lib.selectedLibraryId).firstOrNull;

    return Padding(
      padding: EdgeInsetsDirectional.only(
        top: top,
        end: 20 + (Directionality.of(context) == TextDirection.rtl ? safe.left : safe.right),
        bottom: safe.bottom + 16,
      ),
      child: Align(
        alignment: AlignmentDirectional.topEnd,
        child: SizedBox(
          width: 272,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: cs.primary.withValues(alpha: 0.45)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.alphaBlend(cs.primary.withValues(alpha: 0.1), cs.surfaceContainerHigh), cs.surfaceContainer],
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ListenableBuilder(
                  listenable: Listenable.merge([status, HomeMenuPrefs.instance, BookDockWaiting.state]),
                  builder: (context, _) {
                    final entries = homeMenuEntries(
                      chosen: HomeMenuPrefs.instance.visible,
                      website: website,
                      offline: lib.isOffline,
                      podcasts: lib.isPodcastLibrary,
                      severalLibraries: libraries.length > 1,
                      canRequest: status.canRequest,
                      bookDock: BookDockWaiting.state.value.available,
                      timeline: status.timeline,
                      newReleases: status.newReleases,
                      achievements: status.achievements,
                      downloads: !AppPlatform.lacksDownloads,
                    );
                    return Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final entry in entries)
                        _row(context, entry, libraryName: '${selected?['name'] ?? ''}', podcasts: lib.isPodcastLibrary),
                      // The shelves to customize aren't known without the server.
                      if (!lib.isOffline || entries.isEmpty) ...[
                        if (entries.isNotEmpty) Divider(height: 9, color: cs.onSurface.withValues(alpha: 0.1)),
                        _MenuRow(
                          key: const Key('home-menu-customize'),
                          icon: Icons.tune_rounded,
                          label: 'Customize',
                          quiet: true,
                          onTap: () => Navigator.pop(context, actions.customize),
                        ),
                      ],
                    ]);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, HomeMenuEntry entry, {required String libraryName, required bool podcasts}) {
    final cs = Theme.of(context).colorScheme;
    final isLibrary = entry == HomeMenuEntry.library;
    final note = switch (entry) {
      HomeMenuEntry.bookRequests when (status.openRequests ?? 0) > 0 => '${status.openRequests} open',
      HomeMenuEntry.bookDock when (BookDockWaiting.state.value.count ?? 0) > 0 =>
        bookDockWaitingText(BookDockWaiting.state.value.count),
      _ => null,
    };
    return _MenuRow(
      key: Key('home-menu-${entry.id}'),
      icon: isLibrary && podcasts ? Icons.podcasts_rounded : entry.icon,
      caption: isLibrary && libraryName.isNotEmpty ? entry.label : null,
      label: isLibrary && libraryName.isNotEmpty ? libraryName : entry.label,
      note: note,
      end: switch (entry) {
        HomeMenuEntry.library => Padding(
            padding: const EdgeInsetsDirectional.only(end: 14),
            child: Icon(Icons.unfold_more_rounded, size: 18, color: cs.onSurfaceVariant),
          ),
        HomeMenuEntry.bookRequests => IconButton(
            key: const Key('home-menu-new-request'),
            tooltip: 'New request',
            onPressed: () => Navigator.pop(context, actions.newRequest),
            icon: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.withValues(alpha: 0.16)),
              child: Icon(Icons.add_rounded, size: 18, color: cs.primary),
            ),
          ),
        _ => null,
      },
      onTap: () => Navigator.pop(context, () => actions.open(entry)),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? caption;
  final String? note;
  final Widget? end;
  final bool quiet;
  final VoidCallback onTap;
  const _MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.caption,
    this.note,
    this.end,
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          const SizedBox(width: 16),
          Icon(icon, size: 20, color: quiet ? cs.onSurfaceVariant : cs.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (caption != null) Text(caption!, style: small.copyWith(fontSize: 11)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: quiet ? FontWeight.w500 : FontWeight.w600,
                  color: quiet ? cs.onSurfaceVariant : cs.onSurface,
                ),
              ),
            ]),
          ),
          if (note != null) Padding(padding: EdgeInsetsDirectional.only(start: 8, end: end == null ? 16 : 0), child: Text(note!, style: small)),
          ?end,
        ]),
      ),
    );
  }
}
