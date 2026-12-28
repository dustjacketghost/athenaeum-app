import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../services/update_checker_service.dart';
import '../../widgets/overlay_toast.dart';
import '../../widgets/wavy_progress_indicator.dart';
import '../brand/title_font.dart';
import 'update_notice.dart';

/// Athenaeum: offers an update in a box drawn like Home's cards, in place of
/// Absorb's update dialog. Install turns it into the download box.
Future<void> showUpdateBox(BuildContext context, UpdateInfo info) => _show(context, info, startNow: false);

/// Straight to the download, for a tap on the bubble or the notification.
Future<void> installUpdate(BuildContext context, UpdateInfo info) => _show(context, info, startNow: true);

Future<void> _show(BuildContext context, UpdateInfo info, {required bool startNow}) async {
  final outcome = await showDialog<_Outcome>(
    context: context,
    builder: (_) => UpdateBox(info: info, startNow: startNow),
  );
  if (outcome == null || !context.mounted) return;
  final l = AppLocalizations.of(context)!;
  switch (outcome.result?.status) {
    case UpdateInstallStatus.ok || UpdateInstallStatus.cancelled:
      break;
    case UpdateInstallStatus.permissionDenied:
      showOverlayToast(context, l.updateInstallPermissionDenied, icon: Icons.error_outline_rounded);
    case UpdateInstallStatus.downloadFailed || UpdateInstallStatus.launchFailed:
      showOverlayToast(context, l.updateOpeningInBrowser, icon: Icons.open_in_browser_rounded);
      await launchUrl(Uri.parse(outcome.info.downloadUrl), mode: LaunchMode.externalApplication);
    case null:
      await launchUrl(Uri.parse(outcome.info.downloadUrl), mode: LaunchMode.externalApplication);
  }
}

/// How the box ended. No result: the release has no file for this device, so
/// its page is opened instead.
class _Outcome {
  final UpdateInfo info;
  final UpdateInstallResult? result;
  const _Outcome(this.info, this.result);
}

class UpdateBox extends StatefulWidget {
  final UpdateInfo info;
  final bool startNow;
  const UpdateBox({super.key, required this.info, required this.startNow});

  @visibleForTesting
  static Future<UpdateInfo> Function(UpdateInfo) newest = UpdateCheckerService.newest;

  @visibleForTesting
  static Future<UpdateInstallResult> Function(UpdateInfo, {required void Function(int, int) onProgress}) install =
      UpdateInstaller.downloadAndInstall;

  @override
  State<UpdateBox> createState() => _UpdateBoxState();
}

class _UpdateBoxState extends State<UpdateBox> {
  late bool _downloading = widget.startNow;
  double? _progress;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    if (widget.startNow) _run();
  }

  void _start() {
    setState(() => _downloading = true);
    _run();
  }

  Future<void> _run() async {
    final info = await UpdateBox.newest(widget.info);
    if (!mounted || _closed) return;
    if (!info.isDirectDownload) return _close(_Outcome(info, null));
    final result = await UpdateBox.install(info, onProgress: (received, total) {
      if (mounted) setState(() => _progress = total > 0 ? received / total : null);
    });
    _close(_Outcome(info, result));
  }

  void _cancel() {
    UpdateInstaller.cancel();
    _close();
  }

  /// Closes this box and nothing else. Cancel also ends the download, which
  /// asks to close while the box is still fading out, and a second pop would
  /// take the page underneath with it.
  void _close([_Outcome? outcome]) {
    if (!mounted || _closed) return;
    _closed = true;
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      Navigator.pop(context, outcome);
    } else if (route.isActive) {
      Navigator.of(context).removeRoute(route, outcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final percent = _progress == null ? '' : '${(_progress! * 100).floor()}%';
    return PopScope(
      canPop: !_downloading,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cs.primary.withValues(alpha: 0.45)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.alphaBlend(cs.primary.withValues(alpha: 0.1), cs.surfaceContainerHigh), cs.surfaceContainer],
              ),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _downloading ? _heading(cs, 'Downloading', percent) : _heading(cs, 'Update', 'ready'),
              const SizedBox(height: 18),
              if (_downloading)
                WavyProgressIndicator(value: _progress, trackColor: cs.onSurface.withValues(alpha: 0.16))
              else
                Text(describeUpdate(widget.info), style: TextStyle(fontSize: 14, height: 1.45, color: cs.onSurfaceVariant)),
              const SizedBox(height: 18),
              if (_downloading)
                _soft(cs, l.cancel, _cancel)
              else
                Row(children: [
                  Expanded(child: _soft(cs, l.later, _close)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(style: _shape, onPressed: _start, child: const Text('Install')),
                  ),
                ]),
            ]),
          ),
        ),
      ),
    );
  }

  static final _shape = FilledButton.styleFrom(
    minimumSize: const Size.fromHeight(44),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
  );

  Widget _soft(ColorScheme cs, String label, VoidCallback onPressed) => OutlinedButton(
        style: _shape.copyWith(
          backgroundColor: WidgetStatePropertyAll(cs.onSurface.withValues(alpha: 0.06)),
          foregroundColor: WidgetStatePropertyAll(cs.onSurface),
          side: WidgetStatePropertyAll(BorderSide(color: cs.onSurface.withValues(alpha: 0.12))),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  /// The dashboard's own heading: an icon tile, a small line and a title.
  Widget _heading(ColorScheme cs, String title, String accent) => Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
          ),
          child: Icon(Icons.system_update_rounded, size: 20, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ATHENAEUM',
                style:
                    TextStyle(fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            Text.rich(
              TextSpan(text: title, children: [
                if (accent.isNotEmpty) TextSpan(text: ' $accent', style: TextStyle(color: cs.primary)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: stacksTitleFont, fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
          ]),
        ),
      ]);
}
