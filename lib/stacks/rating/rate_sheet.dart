import 'package:flutter/material.dart';

import 'cawpile.dart';
import 'cawpile_widgets.dart';
import 'personal_rating_card.dart';
import 'rating_default.dart';

bool _waitingForCawpile = false;

/// Rates a book from its page. An unrated book opens on the default rating;
/// one that already has a plain number opens on that number.
Future<void> openRating(BuildContext context, PersonalRatingController rating, CawpileController? cawpile,
    {Color? accent}) async {
  if (_waitingForCawpile) return;
  _waitingForCawpile = true;
  final bool cawpileFirst;
  try {
    cawpileFirst = await opensOnCawpile(rating, cawpile);
  } finally {
    _waitingForCawpile = false;
  }
  if (!context.mounted) return;
  await rateEitherWay(
    context,
    cawpile: cawpile,
    cawpileFirst: cawpileFirst,
    accent: accent,
    askNumber: () => _showNumberSheet(context, rating, cawpile, accent: accent),
  );
}

/// Whether rating starts with CAWPILE: it is the default, it can be used on
/// this book, and the book has no rating yet.
Future<bool> opensOnCawpile(PersonalRatingController rating, CawpileController? cawpile) async {
  if (!RatingDefaultPrefs.cawpile.value || cawpile == null || rating.shown != null) return false;
  if (!cawpile.loaded) await cawpile.ready;
  return cawpile.canStart && rating.shown == null;
}

/// Shows the CAWPILE sheet or the number sheet, and swaps to the other one
/// for as long as the reader asks to. Both answer true to swap.
Future<void> rateEitherWay(
  BuildContext context, {
  required CawpileController? cawpile,
  required bool cawpileFirst,
  required Future<bool> Function() askNumber,
  String? heading,
  Color? accent,
}) async {
  final swap = cawpileFirst && cawpile != null
      ? await showCawpileSheet(context, cawpile, color: accent, heading: heading, offerNumber: true)
      : await askNumber();
  if (!swap || !context.mounted) return;
  await rateEitherWay(
    context,
    cawpile: cawpile,
    cawpileFirst: !cawpileFirst,
    askNumber: askNumber,
    heading: heading,
    accent: accent,
  );
}

/// The plain rating, with the way into CAWPILE under it while the book has
/// no scores yet. True when the reader asks for CAWPILE.
Future<bool> _showNumberSheet(BuildContext context, PersonalRatingController rating, CawpileController? cawpile,
    {Color? accent}) async {
  final swap = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 12, 16 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PersonalRatingEditor(controller: rating, autofocus: true),
          // CAWPILE may still be loading when the sheet opens.
          if (cawpile != null)
            ListenableBuilder(
              listenable: cawpile,
              builder: (context, _) => !cawpile.canStart
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: CawpileEmptyChip(
                          color: accent ?? Theme.of(context).colorScheme.primary,
                          label: 'Rate with CAWPILE',
                          onTap: () => Navigator.pop(sheet, true),
                        ),
                      ),
                    ),
            ),
        ]),
      ),
    ),
  );
  return swap ?? false;
}
