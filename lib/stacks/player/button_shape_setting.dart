/// Whether Settings > Player Cards should offer Button shape. With a Clear
/// background and Icons only on, pills and round buttons are both bare icons
/// in the same places, so picking a shape would change nothing on the card.
bool showButtonShapeSetting({required String buttonFill, required bool iconsOnly}) =>
    !(buttonFill == 'clear' && iconsOnly);
