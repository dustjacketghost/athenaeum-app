import 'package:flutter/widgets.dart';

import '../../services/player_settings.dart';

/// Whether Settings > Player Cards should offer Button shape. With a Clear
/// background and Icons only on, pills and round buttons are both bare icons
/// in the same places, so picking a shape would change nothing on the card.
bool showButtonShapeSetting({required String buttonFill, required bool iconsOnly}) =>
    !(buttonFill == 'clear' && iconsOnly);

/// Shows [child] (the Button shape setting) only while a shape can be seen.
/// Icons only is picked on the player's Edit Layout sheet, so it is read here
/// and again whenever a setting changes.
class ButtonShapeGate extends StatefulWidget {
  final String buttonFill;
  final Widget child;

  const ButtonShapeGate({super.key, required this.buttonFill, required this.child});

  @override
  State<ButtonShapeGate> createState() => _ButtonShapeGateState();
}

class _ButtonShapeGateState extends State<ButtonShapeGate> {
  bool _iconsOnly = false;

  @override
  void initState() {
    super.initState();
    PlayerSettings.settingsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    PlayerSettings.settingsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final iconsOnly = await PlayerSettings.getCardIconsOnly();
    if (mounted && iconsOnly != _iconsOnly) setState(() => _iconsOnly = iconsOnly);
  }

  @override
  Widget build(BuildContext context) =>
      showButtonShapeSetting(buttonFill: widget.buttonFill, iconsOnly: _iconsOnly)
          ? widget.child
          : const SizedBox.shrink();
}
