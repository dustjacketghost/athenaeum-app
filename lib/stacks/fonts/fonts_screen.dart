import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_player_service.dart';
import '../../utils/local_path.dart';
import '../../widgets/absorbing_shared.dart' show CoverPlaceholder;
import '../../widgets/settings_tiles.dart';
import '../book_page/tabbed_book_page.dart' show BlurredCoverBackdrop, CoverBackdropImage;
import '../brand/app_font.dart';
import '../brand/title_font.dart';
import '../site_icons.dart';
import 'recent_book.dart';

/// Settings > Appearance > Fonts: the row that shows the font and opens its
/// page.
class FontsSettingTile extends StatelessWidget {
  const FontsSettingTile({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: AppFontPrefs.changes,
      builder: (context, _) => SettingsTile(
        title: 'Fonts',
        onTap: () => FontsScreen.open(context),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            AppFontPrefs.font.value.label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w600),
          ),
          Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
        ]),
      ),
    );
  }
}

/// Picks the app's font on a preview of the book read or listened to last
/// (Hads' pick, 2026-12-29). A tap changes the whole app at once.
class FontsScreen extends StatefulWidget {
  const FontsScreen({super.key, required this.findBook});

  /// Null for none, also when it can't be reached.
  final Future<RecentBook?> Function() findBook;

  static Future<void> open(BuildContext context) {
    final api = context.read<AuthProvider>().apiService;
    return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FontsScreen(findBook: () => recentBook(api)),
    ));
  }

  /// The account's last book, or the one in the player when the server can't
  /// say.
  static Future<RecentBook?> recentBook(ApiService? api) async {
    if (api is BookOrbitApiService) {
      try {
        return await api.stacksRecentBook();
      } catch (e) {
        debugPrint('[Stacks] recent book for the Fonts page: $e');
      }
    }
    final player = AudioPlayerService();
    final id = player.currentItemId;
    if (id == null) return null;
    return RecentBook(id: id, title: player.currentTitle ?? '', author: player.currentAuthor ?? '', audio: true);
  }

  @override
  State<FontsScreen> createState() => _FontsScreenState();
}

class _FontsScreenState extends State<FontsScreen> {
  static const _tileWidth = 104.0;
  static const _tileGap = 8.0;
  static const _side = 16.0;

  static const _sample = RecentBook(id: '', title: 'The title of a book', author: 'Its author', series: 'Its series #1', audio: true);

  RecentBook? _book;
  ScrollController? _row;

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<void> _find() async {
    RecentBook? book;
    try {
      book = await widget.findBook();
    } catch (e) {
      debugPrint('[Stacks] Fonts page preview: $e');
    }
    if (mounted) setState(() => _book = book ?? _sample);
  }

  @override
  void dispose() {
    _row?.dispose();
    super.dispose();
  }

  /// The row opens with the chosen font in the middle.
  ScrollController _rowFor(double width) => _row ??= ScrollController(
        initialScrollOffset: _middleOf(AppFontPrefs.font.value, width),
      );

  static double _middleOf(AppFont font, double width) {
    const step = _tileWidth + _tileGap;
    final all = _side * 2 + AppFont.values.length * step - _tileGap;
    final middle = _side + font.index * step + _tileWidth / 2;
    return (middle - width / 2).clamp(0.0, math.max(0.0, all - width)).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fonts')),
      body: ListenableBuilder(
        listenable: AppFontPrefs.changes,
        builder: (context, _) => LayoutBuilder(builder: (context, box) {
          final width = math.min(box.maxWidth, 560.0);
          return SingleChildScrollView(
            padding: EdgeInsets.only(top: 4, bottom: 24 + MediaQuery.paddingOf(context).bottom),
            child: Center(
              child: SizedBox(
                width: width,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: _Preview(book: _book),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(64) + 40,
                    child: ListView.separated(
                      controller: _rowFor(width),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: _side),
                      itemCount: AppFont.values.length,
                      separatorBuilder: (_, _) => const SizedBox(width: _tileGap),
                      itemBuilder: (context, i) => _FontTile(font: AppFont.values[i], width: _tileWidth),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: _side), child: _TitlesSwitch()),
                ]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// A picture of the book's page, not one to press.
class _Preview extends StatelessWidget {
  const _Preview({required this.book});

  /// Null while it is being looked up.
  final RecentBook? book;

  static const _coverHeight = 264.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final book = this.book;
    if (book == null) {
      return const SizedBox(height: 500, child: Center(child: CircularProgressIndicator()));
    }
    final lib = context.read<LibraryProvider>();
    final url = book.id.isEmpty ? null : lib.getCoverUrl(book.id);
    final quiet = tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    return IgnorePointer(
      child: ClipRRect(
        key: const ValueKey('fonts-preview'),
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(
          color: cs.surfaceContainerLow,
          child: Stack(children: [
            if (url != null)
              Positioned.fill(child: BlurredCoverBackdrop(child: CoverBackdropImage(url: url, headers: lib.mediaHeaders))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: _coverHeight),
                    child: ClipRRect(borderRadius: BorderRadius.circular(12), child: _cover(url, book, lib.mediaHeaders)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  book.title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface),
                ),
                if (book.author.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(book.author, textAlign: TextAlign.center, style: tt.bodyLarge?.copyWith(color: cs.primary)),
                ],
                if (book.narrator.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Narrated by ${book.narrator}',
                      textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: quiet),
                ],
                if (book.series.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(book.series, textAlign: TextAlign.center, style: quiet),
                ],
                const SizedBox(height: 16),
                Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(book.audio ? Icons.play_arrow_rounded : SiteIcons.bookOpen, color: cs.onPrimary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(book.button, style: tt.titleMedium?.copyWith(color: cs.onPrimary, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// The whole cover in its own shape, tall or square.
  static Widget _cover(String? url, RecentBook book, Map<String, String> headers) {
    final none = SizedBox(width: _coverHeight * 2 / 3, height: _coverHeight, child: CoverPlaceholder(title: book.title, author: book.author));
    if (url == null || url.isEmpty) return none;
    if (isLocalFilePath(url)) {
      return Image.file(File(url), height: _coverHeight, fit: BoxFit.contain, errorBuilder: (_, _, _) => none);
    }
    return CachedNetworkImage(
      imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
      imageUrl: url,
      httpHeaders: headers,
      height: _coverHeight,
      fit: BoxFit.contain,
      placeholder: (_, _) => const SizedBox(width: _coverHeight * 2 / 3, height: _coverHeight),
      errorWidget: (_, _, _) => none,
    );
  }
}

class _FontTile extends StatelessWidget {
  const _FontTile({required this.font, required this.width});

  final AppFont font;
  final double width;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final on = AppFontPrefs.font.value == font;
    // The phone's font has no family of its own to ask for, and a style
    // without one would show the font chosen now.
    final family = font.family ?? Typography.material2021(platform: Theme.of(context).platform).black.bodyLarge?.fontFamily;
    return Semantics(
      button: true,
      selected: on,
      label: font.label,
      excludeSemantics: true,
      onTap: () => AppFontPrefs.setFont(font),
      child: Material(
        color: on ? cs.primary.withValues(alpha: 0.16) : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: on ? cs.primary : cs.outlineVariant.withValues(alpha: 0.3), width: on ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('font-${font.key}'),
          onTap: () => AppFontPrefs.setFont(font),
          child: SizedBox(
            width: width,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('Aa',
                  style: TextStyle(
                      fontFamily: family,
                      fontSize: 30,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                      color: on ? cs.primary : cs.onSurface)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(font.label,
                    maxLines: 1,
                    style: TextStyle(fontFamily: family, fontSize: 12.5, fontWeight: FontWeight.w500, color: cs.onSurfaceVariant)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TitlesSwitch extends StatelessWidget {
  const _TitlesSwitch();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final match = AppFontPrefs.titlesMatch.value;
    Widget choice(String key, String label, {required bool value, String? family}) {
      final on = match == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: Material(
            color: on ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey(key),
              onTap: () => AppFontPrefs.setTitlesMatch(value),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: tt.labelLarge?.copyWith(
                      fontFamily: family, fontWeight: FontWeight.w600, color: on ? cs.onPrimary : cs.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      Padding(
        padding: const EdgeInsets.only(left: 12, right: 16),
        child: Text('Titles', style: tt.labelLarge?.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
      ),
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              choice('titles-marcellus', 'Marcellus', value: false, family: marcellusFont),
              choice('titles-match', 'Same as the rest', value: true),
            ]),
          ),
        ),
      ),
    ]);
  }
}
