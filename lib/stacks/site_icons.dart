// Made by scripts/stacks/make_site_icons.py. Change the list there, not this file.

import 'package:flutter/widgets.dart';

/// The website's icons (Lucide), each drawn as large as the Material icon it
/// replaced in the app, so a screen can swap one in without a size changing.
abstract final class SiteIcons {
  static const _font = 'AthenaeumIcons';

  /// Lucide `bookOpen` at 0.91 of its size, for menu_book_rounded, menu_book_outlined, auto_stories_rounded.
  static const IconData bookOpen = IconData(0xe000, fontFamily: _font);

  /// Lucide `headphones` at 0.90 of its size, for headphones_rounded.
  static const IconData headphones = IconData(0xe001, fontFamily: _font);

  /// Lucide `search` at 0.85 of its size, for search_rounded.
  static const IconData search = IconData(0xe002, fontFamily: _font);

  /// Lucide `x` at 0.94 of its size, for close_rounded.
  static const IconData x = IconData(0xe003, fontFamily: _font);

  /// Lucide `check` at 0.93 of its size, for check_rounded.
  static const IconData check = IconData(0xe004, fontFamily: _font);

  /// Lucide `circleCheck` at 0.91 of its size, for check_circle_rounded.
  static const IconData circleCheck = IconData(0xe005, fontFamily: _font);

  /// Lucide `circleAlert` at 0.91 of its size, for error_outline_rounded.
  static const IconData circleAlert = IconData(0xe006, fontFamily: _font);

  /// Lucide `triangleAlert` at 0.86 of its size, for warning_amber_rounded.
  static const IconData triangleAlert = IconData(0xe007, fontFamily: _font);

  /// Lucide `chevronDown` at 0.80 of its size, for expand_more_rounded.
  static const IconData chevronDown = IconData(0xe008, fontFamily: _font);

  /// Lucide `chevronLeft` at 0.80 of its size, for chevron_left_rounded.
  static const IconData chevronLeft = IconData(0xe009, fontFamily: _font);

  /// Lucide `chevronRight` at 0.80 of its size, for chevron_right_rounded.
  static const IconData chevronRight = IconData(0xe00a, fontFamily: _font);

  /// Lucide `refreshCw` at 0.80 of its size, for refresh_rounded.
  static const IconData refreshCw = IconData(0xe00b, fontFamily: _font);

  /// Lucide `rotateCcw` at 0.80 of its size, for replay_rounded, refresh_rounded.
  static const IconData rotateCcw = IconData(0xe00c, fontFamily: _font);

  /// Lucide `plus` at 0.87 of its size, for add_rounded.
  static const IconData plus = IconData(0xe00d, fontFamily: _font);

  /// Lucide `minus` at 0.87 of its size, for remove_rounded.
  static const IconData minus = IconData(0xe00e, fontFamily: _font);

  /// Lucide `ellipsis` at 0.89 of its size, for more_horiz_rounded.
  static const IconData ellipsis = IconData(0xe00f, fontFamily: _font);

  /// Lucide `chevronsUpDown` at 0.82 of its size, for unfold_more_rounded.
  static const IconData chevronsUpDown = IconData(0xe010, fontFamily: _font);

  /// Lucide `eye` at 0.97 of its size, for visibility_outlined.
  static const IconData eye = IconData(0xe011, fontFamily: _font);

  /// Lucide `eyeOff` at 0.93 of its size, for visibility_off_outlined.
  static const IconData eyeOff = IconData(0xe012, fontFamily: _font);

  /// Lucide `userRound` at 0.80 of its size, for person_outline_rounded.
  static const IconData userRound = IconData(0xe013, fontFamily: _font);

  /// Lucide `library` at 1.10 of its size, for collections_bookmark_outlined, library_books_outlined.
  static const IconData library = IconData(0xe014, fontFamily: _font);

  /// Lucide `bookPlus` at 0.91 of its size, for library_add_rounded.
  static const IconData bookPlus = IconData(0xe015, fontFamily: _font);

  /// Lucide `calendarClock` at 0.88 of its size, for event_available_rounded, new_releases_outlined.
  static const IconData calendarClock = IconData(0xe016, fontFamily: _font);

  /// Lucide `bellRing` at 0.89 of its size, for notifications_active_outlined, notifications_active_rounded.
  static const IconData bellRing = IconData(0xe017, fontFamily: _font);

  /// Lucide `bellPlus` at 0.91 of its size, for notification_add_outlined.
  static const IconData bellPlus = IconData(0xe018, fontFamily: _font);

  /// Lucide `slidersHorizontal` at 0.90 of its size, for tune_rounded.
  static const IconData slidersHorizontal = IconData(0xe019, fontFamily: _font);

  /// Lucide `clock` at 0.86 of its size, for schedule_rounded, calendar_month_rounded, today_rounded, timer_rounded.
  static const IconData clock = IconData(0xe01a, fontFamily: _font);

  /// Lucide `sparkles` at 0.92 of its size, for auto_awesome_rounded.
  static const IconData sparkles = IconData(0xe01b, fontFamily: _font);

  /// Lucide `scrollText` at 0.83 of its size, for history_edu_rounded, auto_stories_rounded.
  static const IconData scrollText = IconData(0xe01c, fontFamily: _font);

  /// Lucide `history` at 0.96 of its size, for history_rounded.
  static const IconData history = IconData(0xe01d, fontFamily: _font);

  /// Lucide `messageCircleQuestionMark` at 0.77 of its size, for psychology_alt_rounded.
  static const IconData messageCircleQuestionMark = IconData(0xe01e, fontFamily: _font);

  /// Lucide `lightbulb` at 0.91 of its size, for lightbulb_outline_rounded.
  static const IconData lightbulb = IconData(0xe01f, fontFamily: _font);

  /// Lucide `userSearch` at 0.93 of its size, for person_search_rounded.
  static const IconData userSearch = IconData(0xe020, fontFamily: _font);

  /// Lucide `send` at 0.82 of its size, for send_rounded.
  static const IconData send = IconData(0xe021, fontFamily: _font);

  /// Lucide `square` at 0.60 of its size, for stop_rounded.
  static const IconData square = IconData(0xe022, fontFamily: _font);

  /// Lucide `volume2` at 0.82 of its size, for volume_up_rounded.
  static const IconData volume2 = IconData(0xe023, fontFamily: _font);

  /// Lucide `audioLines` at 0.90 of its size, for graphic_eq_rounded.
  static const IconData audioLines = IconData(0xe024, fontFamily: _font);

  /// Lucide `skipForward` at 0.60 of its size, for skip_next_rounded.
  static const IconData skipForward = IconData(0xe025, fontFamily: _font);

  /// Lucide `cloudOff` at 0.93 of its size, for cloud_off_rounded.
  static const IconData cloudOff = IconData(0xe026, fontFamily: _font);

  /// Lucide `bookX` at 0.91 of its size, for do_not_disturb_on_outlined.
  static const IconData bookX = IconData(0xe027, fontFamily: _font);

  /// Lucide `bookmark` at 0.89 of its size, for bookmark_rounded.
  static const IconData bookmark = IconData(0xe028, fontFamily: _font);

  /// Lucide `target` at 0.73 of its size, for flag_rounded.
  static const IconData target = IconData(0xe029, fontFamily: _font);

  /// Lucide `quote` at 0.63 of its size, for format_quote_rounded.
  static const IconData quote = IconData(0xe02a, fontFamily: _font);

  /// Lucide `flame` at 0.82 of its size, for local_fire_department_rounded.
  static const IconData flame = IconData(0xe02b, fontFamily: _font);

  /// Lucide `star` at 0.78 of its size, for star_outline_rounded.
  static const IconData star = IconData(0xe02c, fontFamily: _font);

  /// Lucide `galaxy` at 0.98 of its size, for auto_stories_rounded.
  static const IconData galaxy = IconData(0xe02d, fontFamily: _font);

  /// Lucide `fastForward` at 0.66 of its size, for fast_forward_rounded.
  static const IconData fastForward = IconData(0xe02e, fontFamily: _font);

  /// Lucide `drama` at 0.95 of its size, for theater_comedy_rounded.
  static const IconData drama = IconData(0xe02f, fontFamily: _font);

  /// Lucide `cloudSun` at 0.89 of its size, for wb_cloudy_rounded.
  static const IconData cloudSun = IconData(0xe030, fontFamily: _font);

  /// Lucide `penLine` at 0.82 of its size, for edit_rounded.
  static const IconData penLine = IconData(0xe031, fontFamily: _font);

  /// Lucide `signpost` at 0.90 of its size, for signpost_rounded.
  static const IconData signpost = IconData(0xe032, fontFamily: _font);

  /// Lucide `hatGlasses` at 0.74 of its size, for masks_rounded.
  static const IconData hatGlasses = IconData(0xe033, fontFamily: _font);

  /// Lucide `puzzle` at 0.95 of its size, for extension_rounded.
  static const IconData puzzle = IconData(0xe034, fontFamily: _font);

  /// Lucide `smile` at 0.91 of its size, for sentiment_satisfied_rounded.
  static const IconData smile = IconData(0xe035, fontFamily: _font);

  /// Lucide `shieldCheck` at 1.00 of its size, for visibility_off_outlined.
  static const IconData shieldCheck = IconData(0xe036, fontFamily: _font);

  /// Lucide `shieldAlert` at 1.00 of its size, for visibility_off_outlined.
  static const IconData shieldAlert = IconData(0xe037, fontFamily: _font);

  /// Lucide `alertTriangle` at 0.86 of its size, for warning_amber_rounded.
  static const IconData alertTriangle = IconData(0xe038, fontFamily: _font);
}
