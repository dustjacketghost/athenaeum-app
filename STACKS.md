# Athenaeum (Android)

A personal Android listening app for the Athenaeum (BookOrbit fork) server
([dustjacketghost/athenaeum](https://github.com/dustjacketghost/athenaeum)).

It is a modified copy of [Absorb](https://github.com/pounat/absorb), used under the GNU GPL v3 (see [LICENSE](LICENSE)). Changes
made here are listed below, with dates, as the license asks. This is not an
official Absorb release and is not supported by Absorb's developer, so please
don't report problems with this app to them.

## What is different from Absorb

Started 2026-12-07 from Absorb 1.15.1 (`650756f6`).

2026-12-10: now includes Absorb 1.15.1 Beta 6 (pre-release `v1.15.1-314`) plus two later Absorb commits (`9d4029ee`).

2026-12-14: now includes Absorb 1.15.1 Beta 8 (pre-release `v1.15.1-316`, `25002643`).

2026-12-17: now includes Absorb 1.15.1 Beta 9 (pre-release `v1.15.1-317`) plus the later Absorb main work up to its Beta 10 version bump (`0411afcb`), which Absorb had not published as a release yet.

2026-12-21: now includes Absorb 1.15.1 Beta 11 (pre-release `v1.15.1-319`, `55d6a181`). Absorb's own fix for Stats on newer BookOrbit servers came in beside the app's; Hads chose to combine them: Stats keeps the app's website-matching numbers, and "where the time went" now covers every year with Absorb's device groups (Absorb's `_myReadingStats` stays in the file, unused, to keep later merges simple).

2026-12-24: now includes Absorb 1.16.0 (stable release `v1.16.0`, `12021f85`), which takes in Beta 12 and Beta 13. Absorb now paints its own shape-changing play and pause icon on the big play buttons; the app keeps the icons Hads chose there and softly fades one into the other, as Hads picked (`lib/stacks/player/play_icon.dart`, switched by `PlayPauseGlyph.chosenIcons` in `lib/widgets/expressive.dart`). Absorb's new Dock tab and select-several actions belong to its Book Dock library, which this app replaced with its own Book Dock page, so they don't show.

2026-12-28: now includes Absorb's main up to `669776d9` (four changes made after the stable release `v1.16.0`, not in any Absorb release yet): two new phone home screen widgets (Player card and Continue), a fuller Stats widget, and tag, genre and demo limits when managing people. "Build story guides" stays only under AI features in the permission list, as on the website, instead of also under Library where Absorb puts it.

2026-12-31: now includes Absorb 1.16.5 Beta 1 (pre-release `v1.16.5-323`, `f6b414bd`) and two later changes from Absorb's main (`ee20bc5d`). It brings merging a read with the one before it, a Title order setting, the server's yearly book goal in Settings, an optional glow or fireflies on the player card, and support for the Absorb companion, an extra server container this server does not run. Absorb also added its own star rating to BookOrbit books; the app keeps its own rating line there instead (`_serverRatings` is only loaded on other servers, in `book_detail_sheet.dart`).

- **Top bar.** The tabs' title rows end in the notification bell on every tab
  but the player's (Library, Stats and Settings as well as Home, 2026-12-22;
  phones only outside Home). The library button on Library is an icon without the
  library's name to make room. The small "ATHENAEUM" line that sat over page
  titles until then is gone.
  On phones, Home's row is the greeting, search (opens Library with its search
  box ready), a menu and the bell. The menu (`lib/stacks/home/home_menu.dart`)
  drops down with Library (with more than one), Book Radar (with a + to
  start one), Book Dock (with the number waiting), Timeline, Discover, Pick for Me and Downloads, and can also hold
  Bookmarks, Achievements, Year in Review and Go Offline. Customize Home's Menu
  tab orders and hides them (`home_menu_prefs.dart`, kept per account). The
  offline icon shows on Home only while something is off. The hooks are in
  `home_screen.dart`, `home_customize_sheet.dart` and `absorb_page_header.dart`.
  The Library header measures its own height
  (`lib/stacks/layout/measured_height.dart`, 2026-12-16) instead of Absorb's
  fixed heights, which had cut the search bar in half.
- **Own app identity.** A `stacks` Android build flavor with the app id
  `com.hadsdawson.stacks` (kept after the GitHub account rename so installed copies keep updating), the name "Athenaeum", and its own launcher and
  splash icons (`android/app/src/stacks/res`, made by
  `scripts/stacks/make_icons.py`). The launcher icon is a painting of a temple
  over an open book (`scripts/stacks/icon_art/`); Settings > App icon offers it
  in Twilight purple (the default), Celestial indigo, Amethyst and rose,
  Midnight teal, Royal cobalt and Cosmic plum (`lib/stacks/app_icons.dart`,
  names set in `rebrand.py`). The splash screen shows Twilight purple too.
  It installs beside Absorb rather than over it.
- **Athenaeum branding instead of Absorb's** (2026-12-11). `scripts/stacks/rebrand.py`
  swaps the app's name in `lib/l10n/app_en.arb` and some Dart, Kotlin and
  widget layout strings at build time, so the source files stay identical to
  Absorb's and its updates merge cleanly. Headers read ATHENAEUM, the sign-in,
  loading and welcome screens show the chosen icon painting instead of Absorb's
  wave (`lib/stacks/brand/stacks_brand.dart`), home screen widgets, the casting
  notice, Stats session names and new sign-ins on the server say Athenaeum, and
  shared logs no longer say to send them to Absorb's developer. Settings > Issues
  & Support leaves out Absorb's bug tracker, Discord and contact email. Settings keeps a "Built on Absorb" card with its developer's donation
  link. Left as Absorb on purpose: the `absorb://` sign-in address, the
  User-Agent, package and channel ids, the watch link and non-English text.
- **One name for the server, and "Ebook"** (2026-12-11). `rebrand.py` also calls
  the server "Athenaeum" wherever Absorb's English text says "BookOrbit" or
  "Audiobookshelf" (`SERVER_NAME`; where a line names both the app and the
  server, the app becomes "the app"), and spells "E-book" as "Ebook" like the
  rest of the app. Kept as facts: "Imported from Audiobookshelf" and
  Audiobookshelf's own version notice. The fork's own messages say "Couldn't",
  as Absorb's do.
- **Plain wording only.** "Play", "Now Playing" and "Finished" instead of
  Absorb's own vocabulary, everywhere in the English text; the "Classic wording"
  switch is hidden since both settings now read the same.
- **Reading status you can see** (2026-12-09). Book details shows the status as a colored
  tag on the cover's corner, and the player has a colored Status button
  (`lib/stacks/status/`). Both open the full status list. Marking a book
  Abandoned in the app also takes it off Now Playing and deletes its download;
  tapping the toast that says so undoes it (2026-12-11): the status goes back,
  the book returns to Now Playing and the download starts again (an ebook
  kept for offline is kept again), and the toast says so only when it did.
- **Status badges on library covers** (2026-12-09). Library grid covers show a small
  round badge at the top right copied from the website: a dark circle with the
  status's Lucide icon in its website color (Unread shows none). Status icons and
  colors across the app use the website's set (`lucide_icons_flutter`).
  Settings > Library > "Show reading status badge" turns it off
  (`lib/stacks/status/cover_status_badge.dart`).
- **Edit or delete a read** (2026-12-14). Tapping an attempt on a book's
  Reading log opens a sheet to change its start and end dates and its outcome,
  or delete it, as the pencil and bin on the website's Reading log do
  (`lib/stacks/status/attempt_editor.dart`). Delete shows only to accounts
  that may edit book details, as on the website. The book's status is asked
  again afterwards, since deleting its only finished read takes it off Read.
- **Website icons on the Athenaeum screens** (2026-12-11). The screens this
  fork adds (Discover, requests, series, ratings, story guides, recaps,
  Reading and Listening help, Year in Review) and its entries in Settings, the
  player and the reader draw the website's Lucide icons instead of Material's.
  Lucide fills more of its box, so each one is copied into a small font of its
  own, `assets/fonts/athenaeum_icons.ttf`, scaled to be as large as the icon it
  replaced (no longer on its longer side, covering no more of the box): no
  `size:` changed. Use `SiteIcons.<name>` (`lib/stacks/site_icons.dart`);
  to add one, list it in `scripts/stacks/make_site_icons.py` and run it. Rating
  stars stay Material's filled star. Lucide is ISC licensed
  (https://lucide.dev/license).
- **Chosen icons everywhere** (2026-12-12). Every icon the app draws is now
  one Hads chose on the Icon picks page: an icon the website also has uses the
  website's choice (Huge Icons as the base, with Solar, IconOven and others),
  and the app-only icons use their own picks. No Dart file names a different
  icon. Instead `scripts/stacks/swap_icons.py` runs in the build, just before
  the app is built, and redraws the glyphs inside the three icon fonts the
  build packs into the app: Flutter's Material icons, Lucide, and
  `athenaeum_icons.ttf`. The first two belong to the build tools, so the build
  puts them back afterwards. `scripts/stacks/icons/choices.json` lists which icon
  name gets which drawing (about 610 names; one not listed stays as it is, so a new
  icon from Absorb shows as Material until it gets a choice) and
  `outlines.json` holds the drawings as filled outlines, made ahead of time by
  `make_icon_outlines.py` so the build downloads no icons. Line icons are
  drawn at one weight (1.5 on a 24 box) and at their natural size. The filled
  star, heart, bookmark and dot stay solid, since the app uses them to show
  that something is on. Since 2026-12-28 so do the tab you are on, locks, check
  marks and the play and pause buttons: Huge Icons has no free solids, so the
  website's `drawn.json` holds filled-in ones (`athenaeum:...-solid`). A tab
  whose solid would also show elsewhere uses the plain Material name for it
  (`Icons.library_books`, `Icons.bar_chart`). Not changed: the launcher icons and the pictures
  Android itself draws (notification, home screen widgets, Android Auto). The
  families and their licenses are in `scripts/stacks/icons/LICENSES.md`;
  Settings credits Solar and Font Awesome in the "Built on Absorb" card, and
  Settings > Licenses (under that card) shows every family's own license text
  from `scripts/stacks/icons/NOTICES.txt` beside the licenses of the app's
  other parts. To
  change an icon, edit `choices.json`, run `make_icon_outlines.py` (its first
  lines say how) and commit both files.
- **Orbit spinner** (2026-12-28). Every loading ring is the website's orbit
  spinner (`lib/stacks/brand/orbit_spinner.dart`). The code keeps asking for
  Flutter's `CircularProgressIndicator`; `rebrand.py` swaps the name at build
  time, so tests should look for it with `find.bySubtype`. A ring with a
  `value` stays a ring.
- **Explicit books** (2026-12-11). Books the website flags Explicit show a small
  red "E" just before their title (library, home, search, series, collections,
  playlists, book details) instead of on the cover; Settings > Library > "Show
  explicit badge" still turns it off. The library's Explicit filter works, the
  edit sheet's Explicit switch saves to the website, and people the website
  doesn't allow explicit content never get those books and don't see the filter
  (`lib/stacks/explicit/`, server `PUT /books/:id/explicit`, filter field
  `explicit`, permission `explicit_content_blocked`).
- **BookOrbit-only sign-in** (2026-12-10). The phone and TV sign-in screens
  no longer offer Audiobookshelf or show Absorb's "BookOrbit support is new"
  notice, and Audiobookshelf setup links are refused
  (`lib/stacks/signin/bookorbit_only.dart`). The Audiobookshelf code itself
  stays so Absorb updates keep merging cleanly.
- **Rating marker on library covers** (2026-12-10). Rated books show the
  website's small dark pill at the bottom left of their library cover: a star
  in the website's color for that rating and the rating on your scale (out of
  10 or 5). It sits above the Finished / Saved banner and updates as soon as
  you rate a book (`lib/stacks/rating/cover_rating_pill.dart`). With CAWPILE
  ratings on, a scored book shows its exact score, such as 8.3, instead of the
  rounded 8 (2026-12-29, needs website #318).
- **Typed ratings out of 10** (2026-12-10). On the 10-point scale the rating
  sheet has a number field instead of stars, like the website: 1 to 10 in
  steps of 0.5 (`parseTenPointRating` in `lib/stacks/rating/personal_rating.dart`
  uses the website's rule). Done, leaving the field or closing the sheet
  saves; an empty field removes the rating. The 5-star scale keeps its stars.
- **CAWPILE ratings** (2026-12-13). With "CAWPILE ratings" turned on in the
  website's settings, book details show the website's dashed CAWPILE chip under
  My rating. It opens a sheet with all seven categories scored 1 to 10, a
  Fiction / Non-fiction switch and an info popup per category (the website's
  wording); Save sets the stars (`PUT /books/:id/cawpile`): the score rounded
  to a whole number and halved, the website's rule since 2026-12-20
  (`cawpileStars`, keep the two alike). Once scored, a
  folding "CAWPILE 6.3" pill shows the seven scores as bars with Edit scores.
  Stars changed by hand get the website's dot and Match CAWPILE. The finished
  prompt offers Rate with CAWPILE too (`lib/stacks/rating/cawpile*.dart`).
  Each category shows the website's icon instead of its letter (2026-12-14):
  the seven are `SiteIcons` glyphs (Lucide stand-ins, redrawn as Hads' picks
  by `swap_icons.py`, the same picks as the website's chip). The sheet leaves
  out the website's star row and "saves as" line (2026-12-22, Hads' choice).
- **Default rating** (2026-12-22). Settings > Website settings > Default rating
  is 5 stars, 10 points or CAWPILE. The first two are the account's rating
  scale; CAWPILE is kept on the phone (`lib/stacks/rating/rating_default.dart`)
  and turns the account's CAWPILE switch on. With it, Rate and the finished
  prompt open the CAWPILE sheet for an unrated book, and a small "/10" (or
  "/5") button swaps to a plain number (`lib/stacks/rating/rate_sheet.dart`).
  A book that already has a plain number still opens on that number.
- **Rated / Not rated library filter** (2026-12-10). The library's filter
  list has Rated and Not rated, which ask the server for books with or
  without your personal rating (the server's `rating` rule, `isNotEmpty` /
  `isEmpty`). BookOrbit only.
- **Website-style library filter** (2026-12-22). On a BookOrbit library's
  Books tab the Filter tab is the website's filter panel
  (`lib/stacks/filters/`): active filters on top, stacked (all must match),
  then every website field to add one, grouped Book, Reading, CAWPILE (when
  the account uses it), Library and files, Metadata and Custom fields, with
  the website's names and icons. A field opens its own screen (checklist
  with search, quick picks, stars, dates, numbers) and every change applies
  at once, with a live "N books match" count. The filter is kept as the JSON
  of a rule group in the library's filter value (`LibraryFilter.rules`) and
  sent as `rules.<base64>`, which `_translateFilter` turns back into rules.
  Downloaded is the phone's own rule (`app:downloaded`), checked on the
  phone and never sent. A filter picked elsewhere (a genre chip) shows as
  its rules. Advanced builder opens the Smart Scope editor in a filter mode
  (`SmartScopeEditorScreen.editFilter`) for groups and any-of. Podcasts,
  the Series tab and Audiobookshelf keep the old list.
- **Linked editions as one book** (2026-12-10). Library, search, series,
  author and Home lists send the server's `collapseLinked`, so editions
  linked on the website (an ebook and its audiobook, or two narrators) show
  as one card, led by the one read last, with the website's layers pill and
  count. A book page shows an Editions row like the website's: a pill per
  edition with its formats, name and your progress; tap one to open it
  (`lib/stacks/editions/book_editions.dart`).
- **Phone alerts while the app is closed** (2026-12-10). The background check
  (Settings > Notification settings) is on by default, every 30 minutes, so the
  server's alerts (a requested book arrived, a story guide finished) reach the
  phone. It also reads Coming soon and sends one alert on the day a followed
  book comes out, per format date, up to two days late if the phone held the
  check back. Tapping it opens Coming soon in Discover (`lib/stacks/releases/release_day_alerts.dart`).
- **No in-app pop-ups for server notifications** (2026-12-22). Absorb shows
  every new BookOrbit notification as a pop-up while the app is open; here they
  only go to the notification list, and the notification bell gives a short
  wiggle instead (still on e-ink or with reduced motion). The bell with its
  unread badge is `lib/stacks/notifications/notification_bell.dart`.
- **Short messages drop in at the top** (2026-12-23). Absorb's toast sat over
  the tab bar in a see-through box, in the overlay's fallback typewriter font.
  Here `showOverlayToast`, `showOffer` and `LiveOverlayToast` keep their calls
  (`lib/widgets/overlay_toast.dart`) but draw `lib/stacks/messages/top_message.dart`:
  a pill in the color of a Settings row under the status bar, error-colored for
  the problem icons, put away by a tap or a swipe up. The fork's own screens use
  it too instead of snack bars. The iOS glass toast is still Absorb's. One with
  an action stays up only for a screen reader, asked of the phone itself
  (`screen_reader.dart`, `StacksScreenReader.kt`, 2026-12-30): Flutter also says
  so while a password manager or the like reads the screen.
- **Notification inbox** (2026-12-22). The notification page
  (`server_notifications_screen.dart` keeps the list and the server calls) is
  drawn by `lib/stacks/notifications/notification_inbox.dart`: flat rows with
  one line of text each, and a floating pill of icons that filters them (All,
  Unread, Needs you, Library, Book Dock, Requests, Guides, Awards, in
  `notification_filters.dart`). The server can't filter, so a filter loads
  further pages until its rows fill the screen. Mark all read, Clear all and
  Settings are icon buttons in the header instead of a menu. Home's header has
  a bell that opens the page (`header_bell.dart`), hidden for an account
  without server notifications.
- **Year in Review** (2026-12-10). The Stats tab's Year in Review section has a
  button for the full review, the same as the website's Year in Review page:
  books, hours, reading and listening split, last year compared, goal, reading
  personality, months, habits, top books, authors and genres, a highlight and
  every finished book with its rating (`lib/stacks/year_review/`). It reads the
  fork server's `GET /year-review/:year` (needs website PR #196).
- **Stats from the My Reading routes** (2026-12-17). BookOrbit retired the old
  web stats routes (`reading-heatmap`, `peak-hours`, `completion-timeline` and
  others) in the Dec 13 website sync, and keeps its activity routes to its own
  iOS app, so Absorb's `_openStats` and `_finishedIn` in
  `lib/services/bookorbit_api_service.dart` read the web's My Reading routes
  instead (`reading-year`, `reading-calendar`, `reading-rhythm`,
  `finished-books`, `genre-hours`, `session-length`), a year at a time
  (`test/stacks/open_stats_test.dart`). When an Absorb merge touches those
  methods, keep the fork's version unless Absorb has moved to the same routes.
- **Home looks like the website's dashboard** (2026-12-11). Home greets you by
  name ("Good afternoon, Hads") and shows the website's dashboard widgets: the
  Reading Streak as a banner, the others as small tiles two to a row. Tapping a
  tile opens its fuller card, where the yearly reading goal can be set, books
  open their details and Out Tuesday opens Book Radar. Shelves sit in the
  website's bordered panels with its icons and a count. Customize Home has a
  Widgets tab beside Shelves to show, hide and reorder them; the choices stay
  on the phone per account, apart from the website's. The numbers come from the
  server's `POST /dashboard/widgets/batch`, so they match the website
  (`lib/stacks/home/`, hooks in `home_screen.dart`, `home_section.dart`,
  `home_customize_sheet.dart` and `absorb_page_header.dart`).
- **Home widget sizes** (2026-12-14). Every dashboard widget but the Reading
  Streak banner can be Small (half the width, the default), Wide (the full
  width) or Large (the full width and taller, showing more: up to five books in
  progress with a "See all", more of the day's highlight, and so on). Press and hold
  a widget to pick its size or hide it, or use the size chip in Customize Home's
  Widgets tab. Sizes are kept with the other widget choices on the phone; the
  website's widgets have fixed sizes, so there is nothing to share with it.
- **Pick for Me** (2026-12-16). The website's Pick for Me card is a Home
  widget, and a wand button at the top of the Library opens the same picks in
  a sheet (`lib/stacks/home/pick_for_me_button.dart`, hook in
  `library_screen.dart`). One book at a time with why it was picked; Again
  shows the next. Listen (headphones) and Read (open book) show for the
  formats the book has, and Start for a book with neither
  (`lib/stacks/home/start_book.dart` plays the audiobook or opens the reader).
  A series is only offered at book 1, or at your next book once you have
  started it (the server's rule). The widget is asked for in a batch of its
  own, because a server older than its December 2026 update turns down a whole
  batch over an id it does not know; such a server shows "Needs the latest
  website update". The wand is Hads' pick for the `dices` Lucide icon.
- **Out Tuesday follows Book Radar** (2026-12-14). The Out Tuesday widget
  lists the books you requested or follow on Book Radar that come out on the
  coming Tuesday (today on a Tuesday), with "In library" once a book has
  arrived, and its button opens My requests. It reads the same widget from the
  server, so it needs the website change that made the switch (website PR #220);
  an older server still sends New Releases books.
- **Home widgets follow the website's dashboard** (2026-12-16). BookOrbit's new
  website dashboard dropped Reading DNA, Neglected Gems, Reading Rhythm,
  Diversity Score, Library Overview, Year Projection and The Long Wait, so the
  app dropped them too (Hads asked that any card the website loses goes from
  the app as well). Home keeps Reading Streak, Currently Reading, Reading Goal,
  Out Tuesday, Monthly Challenge and Highlight of the Day. Saved choices that
  name a dropped widget are skipped when read.
- **"Previously..." before later books** (2026-12-10). Starting book 2 or later of
  a series from the beginning pauses it and reads the series recap aloud (the
  story so far, else the nearest earlier book's recap), then carries on. Skip
  goes straight to the book. The server's text-to-speech voice reads it and the
  server keeps the recording, so a paid voice is paid once; without one the
  phone's voice reads it. With no recap yet but a story guide to write one from,
  a toast asks first. A book started while the app was off screen (the car, the
  lock screen, a watch) gets one "Missed the recap?" toast when the app is next
  opened within the book's first 30 minutes (2026-12-11). Settings > Playback >
  Series recaps turns it off
  (`lib/stacks/story/previously.dart`, server `GET /books/:id/previously`).
- **Skip sex scenes** (2026-12-11). Settings > Playback > Scene skip, off by
  default. For an audiobook with an EPUB, the server's AI scan finds the sex
  scenes in the text (started from the app when there is none and the person has
  the "Use scene skip" permission). The app places each scene in the audio the
  way Find in audiobook estimates a spot (sync points or the matching audio
  chapter, else the scene's share of the book), pads it a few seconds, and jumps
  past it while playing. A toast "Skipped a scene. Tap to hear it." goes back to
  its start and leaves it alone after that (`lib/stacks/scene_skip/`, server
  `GET/POST /books/:id/scene-skip`).
- **Updates come from this repo.** The in-app updater and the "what's new"
  link read this repo's GitHub releases.
- **Update check on every open** (2026-12-22). Absorb looks for an update at
  most every 12 hours and shows a pop-up. Here every open looks, unless GitHub
  answered in the last 5 minutes, and a check without an answer doesn't count
  (`update_checker_service.dart`). A new version wiggles the bell with an
  "Update ready" bubble under it, once per version and only when the bell can be
  seen; it counts on the bell and stays on top of the notification page until
  installed or swiped away (`lib/stacks/updates/`). Settings > Check for update
  and the download use a box drawn like Home's cards, so Absorb's
  `update_dialog.dart` is no longer used.
- **Build and release.** `.github/workflows/stacks.yml` builds every pull
  request and publishes a signed release for every push to `main`, keeping the
  newest 10 releases and deleting older ones (2026-12-11).
- **Front page.** `.github/README.md` is what the repository's front page
  shows, so Absorb's own `README.md` stays untouched (2026-12-11).
- **Listening help.** A "Listening help" player button (`lib/stacks/listening/`)
  asks the server's reading help "What just happened?" or "Who is...?" about an
  audiobook with a companion EPUB, using only the ebook text before the spot
  being heard (found by transcribing the last few seconds, else estimated a
  little early). Needs the fork server's `POST /reading-help` and reading help
  turned on in its AI settings.
- **Reading help in the reader.** Selecting text in an EPUB shows a Reading
  help button: "Who or what is ...?" for a short selection and "Explain this
  passage" for any, from the pages up to the selection only.
- **Recaps you can hear.** "Listen" on "Previously in this series" and on
  reading help answers reads them with the server's text-to-speech voice
  (`POST /recap-audio/speak`, kept on the server so each text is paid once),
  else the phone's voice (`flutter_tts`; the stacks flavor's manifest declares
  the TTS service query), pausing the audiobook meanwhile. Settings > Playback >
  Recap and reading help voice shows which voice is used (`GET
  /recap-audio/voice`), plays a sample, and sets their own speed, 0.5x to 2x,
  1.25x to start, apart from the book's (2026-12-13,
  `lib/stacks/listening/recap_voice.dart`). "Where was I?": an audiobook played again after 3+ days
  away offers a toast that opens Listening help on a recap of where you stopped.
- **Constellations follows the audiobook.** "Follow my audiobook" sets the
  chapter to the last one finished before the spot being heard (found as for
  Listening help) and keeps doing so each time Constellations opens, until a
  chapter is picked by hand. Only when the guide was built from this book's EPUB.
- **Saved per account** (2026-12-11). The Constellations chapter and "Follow my
  audiobook" choice, Coming soon's covers/list/calendar view and Discover's filters are kept for the
  signed-in account, not the whole phone (`lib/stacks/account_prefs.dart`;
  choices saved before this are still read until the account saves its own).
- **Discover as a tab hold shortcut** (2026-12-09, New Releases until 2026-12-29). Settings > Advanced >
  tab hold shortcuts (and the hold menu) offer "Discover" when the account may
  open any part of it; shortcuts picked before keep working (`lib/stacks/releases/new_releases_hold.dart`).
  "Discover: Coming soon" opens it on that tab, for an account that has it (2026-12-30).

- **Marcellus as the app's font** (2026-12-31). Settings > Appearance > Fonts
  offers the title font for everything else too, as the website does. The text
  uses its own copy of the file (`assets/fonts/ui/marcellus-400.ttf`), which
  says it is regular, so Flutter still draws bold words bold; titles keep theirs.
- **Discover** (2026-12-29). The website's Discover page in the app, in place of
  the New Releases page (`lib/stacks/discover/`; server calls in
  `lib/services/stacks_discover_api.dart`). Tabs: For you (suggestions from
  outside the library, by your reading, a collection, a Smart Scope or books you
  pick, with format, rating and series filters), Coming soon (followed authors
  and series, grouped by release day, or as a calendar) and Saved. Each tab
  shows by its own permission. Every cover has a Not interested and a Request
  button; one tap asks for the server's default formats, with Undo. The date
  chips show a filled book or headphones, and a date only for a format that
  comes out on another day. Tapping a cover opens a card with the full summary,
  holding it a short menu. Discover settings holds what the New Releases page
  had at its top, the followed names, the last 30 days of requests and what was
  hidden. Needs the website change that added `/discover-hub` (website PR #323).
  Two filled icons were added to the icon font on the plain Material names
  `Icons.menu_book` and `Icons.headphones`, used only in Discover.
  Covers take the app's cover shape setting, the open library's own one first
  (2026-12-30). A book on its way with both formats shows its audiobook cover
  where covers are square and its ebook cover where they are tall (2026-12-31,
  needs the website's `otherCoverUrl`). A book with only a picture of the other
  shape shows it whole over a soft copy of itself. Coming soon is shown as covers,
  a list with a date for each format (`discover_rows.dart`) or a calendar, picked
  from a menu in the header. The calendar's chosen day has its own switch between
  covers and the list.
- **Follow from author and series pages** (2026-12-09). An author's page and a
  series' page have the website's Follow / Following button, which follows the
  name for Coming soon (`lib/stacks/releases/release_follow_button.dart`).
  Shown only on BookOrbit with New Releases access.
- **Website settings from the app** (2026-12-14). Settings > Website settings
  (`lib/stacks/account/website_settings_screen.dart`) changes the account's
  rating scale, CAWPILE switch, Show Book Radar, request language and
  reading sharing level, the same settings the website keeps. Requests sent from
  the app now carry the request language when one is set (`_withRequestLanguage`
  in `lib/services/stacks_account_settings_api.dart`). In the admin user editor,
  the website's own permissions (AI features group, New Releases) are listed,
  "Allow explicit content" sits in a Content card, and the person's monthly AI
  limit can be set (`lib/stacks/admin/`); presets leave restrictions such as the
  explicit block alone. Admin > AI turns AI features on or off (asking first,
  with the website's privacy wording, the first time) and sets each feature's
  and the whole server's monthly limit.
- **Age groups, genres and tags** (2026-12-14). Book details shows the book's
  age group (Middle Grade, Young Adult, ...) as a coloured badge under the
  title, from the website's age groups (`GET /age-groups`, kept for the
  session in `lib/stacks/taxonomy/age_groups.dart`); each group keeps its own
  colour, turned from the book page's colour. Genres and tags left the mixed
  row of chips: genres sit under a "Genres" label with the icons Hads picked
  (matched by name like the website, `genre_icons.dart`; the drawings are in
  `taxonomy_icon_bodies.dart`, copied from the website), and tags start folded
  under a "Tags" bar with their count. The other chips sit under "Details".
  Settings > Library sets the badge and the genre pills to Text, Icon and text
  (the default) or Icon, saved on the phone.
- **Genre and tag picker, Age group in the editor** (2026-12-16). While the
  website's genre and tag lists are on (`GET /genre-policy` answers
  `fromLists: true`), the editor's Genres and Tags boxes get a Browse button
  that opens a bottom sheet copied from the website's pop-out panel: search,
  the genres with their icons, the tags under their group headings, words on
  the book that the lists don't hold (with a remove cross), and, for accounts
  with `manage_metadata_config`, Add genre / Add tag for a searched word that
  isn't on the lists (`POST /taxonomy-lists/words`). Ticks go straight into
  the boxes. The typing suggestions under the boxes also come from the lists
  then. BookOrbit books (not Book Dock files) get an Age group row of chips;
  a change saves through `PUT /books/:id/age-group` in the same Save. Code in
  `lib/stacks/taxonomy/taxonomy_lists.dart`, `taxonomy_picker_sheet.dart` and
  `age_group_chooser.dart`. The library filter's genre and tag lists now read
  up to 500 genres and 1,000 tags instead of the 100 most used.
- **Single genre and tag words from search results** (2026-12-16). In the
  editor's Match tab, comparing a result shows the Genres row's words from
  every likely result in one list (the website's word picker, website PR
  #247) in place of Absorb's whole-row "other sources" list, and adds a Tags
  row. Each word has small site marks, is grouped by where the lists send it
  (Genres, Tags, Age group, Pick one, Not on your lists) and is picked or
  unpicked with a tap; a sparkles button picks the words two or more sites
  agree on (its label shows on long press). Accounts with
  `manage_metadata_config` can tap a word that isn't on the lists to add it
  as a genre or tag, make it the same as list words, or exclude it, saved to
  the lists at once (`POST /taxonomy-lists/words`,
  `PUT /taxonomy-lists/translations`). Keep / Merge / Replace still apply.
  Apply writes the picked genres, tags and age group (Book Dock files too).
  Code in `lib/stacks/taxonomy/match_word_picks.dart`,
  `match_word_picker.dart` and `match_tags_card.dart`, hooked into
  `lib/widgets/bookorbit_match_view.dart`.

- **Book details slide up as a sheet again** (2026-12-21). Absorb 1.15.1
  Beta 10 work opens a book's details as a card in the player card's place,
  turned over from the player card on Now Playing. Here they open as the tall
  sheet that slides up from the bottom, as before, from Now Playing, Library
  and everywhere else (`showBookDetailSheet` in
  `lib/widgets/book_detail_sheet.dart`); Now Playing's Book Details button no
  longer turns the player card over (`_openDetails` in
  `lib/widgets/card_buttons.dart`). Series, author, narrator and episode
  details still open as cards.

- **Poster book page** (2026-12-21). The phone's book page now opens on the
  poster layout: the big centred cover over a blurred copy of itself, the
  title and byline under it, one ratings strip (the web average, which opens
  to each site's rating, beside your own rating, which is your CAWPILE score
  once you have one and opens to its seven scores), Play over one joined
  toolbar (Read, download, Mark Finished, Preview, More, always rounded
  whatever the Player Cards button shape), the series recap, then Overview,
  Chapters and Details tabs. Settings > Appearance > Book page layout picks
  Poster, Tabs or Classic. Code in `lib/stacks/book_page/poster_book_page.dart`;
  the sheet's `actionItems` feed both Absorb's tile rows and the toolbar.
  On Overview, the story guide and the Scene skip card sit together above Your
  Reading (2026-12-24). A story guide status that can't be loaded says why on
  the card, with Try again, instead of hiding it.
- **Site ratings on your scale** (2026-12-22). Sites rate out of 5; with the
  website's Rating scale on 10 points, the web average, each site's chip and
  the Community Rating filter (Library filters and smart scopes) read out of
  10, like your own rating. Saved ratings and filters stay out of 5
  (`RatingScale.site` in `lib/stacks/rating/personal_rating.dart`,
  `siteRatingStars` in `lib/stacks/filters/filter_fields.dart`).
- **Book Dock on its own page** (2026-12-22). Absorb lists Book Dock as one
  more library. Here it is a page of its own, as on the website
  (`lib/stacks/book_dock/`): one row per file saying what it waits for, chips
  with counts, and a search done by the server. A tile in Settings opens it
  and shows how many files wait, and so does a tap on a Book Dock
  notification. The Library's search adds an "In Book Dock" part. The
  `book-dock` library routes in `bookorbit_api_service.dart` stay, since the
  file details sheet uses them; only the libraries list leaves it out.
- **Timeline** (2026-12-23). The website's Timeline in the app
  (`lib/stacks/timeline/`, `lib/services/stacks_timeline_api.dart`): every
  reading day with its sittings, and a month of covers that opens from the bar
  on top. A sitting opens with its parts and can be moved, corrected, deleted
  or used to narrow the list to its book; sessions can be added by hand. It
  opens from the Home menu and from its section on Stats
  (`timeline_stats_section.dart`), and shows only when the server lists the
  `reading-timeline` feature. The list is laid out from
  `/reading-timeline/calendar` and loads its days 14 at a time, by their place
  in that calendar. Clock times are in the account's time zone, which needs the
  `timezone` package. A section added to Stats later now goes after the one it
  follows, not to the end of a saved order (`lib/stacks/layout/section_order.dart`).
- **Narrator on audiobook requests** (2026-12-23). The request sheet has a
  Narrator line on servers with `book-request-narrator`
  (`lib/stacks/requests/request_narrator.dart`). It stays on Any narrator
  until opened, and then lists the recordings the search found. The narrator
  shows on the request and in its details.
- **Book Radar** (2026-12-30). Book Requests goes by the name the website took
  over from BookOrbit, with the website's radar icon (`hugeicons:radar-03`) in
  Home's menu, Settings and the tab hold shortcuts. Absorb's own text keeps its
  words in the source; `rebrand.py` renames it at build time. Buttons that ask
  for a book, single requests and their notifications keep the book with a plus.
- **Series on book requests** (2026-12-29). A request for a book in a series
  shows "The Expanse #6.5" under its title, in the list and in its details
  (`seriesLine` in `lib/stacks/requests/stacks_request_row.dart`), like the
  website. Half numbers are rounded down for a server without
  `book-request-decimal-series`, which would refuse them (`_requestBody` in
  `lib/services/stacks_requests_api.dart`).
- **Couldn't Check and Check again on book requests** (2026-12-29). A request
  with no release date says Couldn't Check when a book site refused or didn't
  answer. The button beside the status asks the sites again, and holding it or
  opening the request lists what each one said
  (`lib/stacks/requests/release_check.dart`). Shows only when the server sends
  `releaseCheck` with a request (website #317).

## Installing on a phone

1. On the phone, open this repo's
   [latest release](https://github.com/dustjacketghost/athenaeum-app/releases/latest)
   and download the `.apk` file.
2. Open it and allow your browser to install unknown apps when Android asks.
3. Sign in with the same server address and account you use in Absorb.

After that, the app checks this repo for updates by itself. Obtainium also
works: add `https://github.com/dustjacketghost/athenaeum-app` as an app.

## Signing key

Updates only install over the app if they are signed with the same key.

- The key is kept in the repo only encrypted, at
  `android/stacks-signing/stacks-release.jks.enc`.
- It is locked with the `STACKS_SIGNING_PASSPHRASE` repository secret, which is
  also the keystore and key password (alias `stacks`).
- Only a build of `main` unlocks it. Pull request builds, and builds started
  by hand from another branch, are signed with a throwaway key, so they prove
  the build works but can't install over the real app.
- A build of `main` makes the key if it is missing, and the publish job commits
  the encrypted file. See `scripts/stacks/setup-signing`.
- Keep a copy of the passphrase somewhere safe. Without it, a new key has to be
  made, and the app has to be uninstalled and reinstalled once.

## Versions

Each release has two install files: `...-arm64-v8a.apk` for 64-bit ARM phones
(nearly every phone, much smaller) and `...-universal.apk` for any phone. The
in-app updater picks the arm64 one when it fits.

Releases keep Absorb's version name and use build numbers from 100001 up
(100000 plus the workflow run number), so every build here is newer than any
Absorb build and updates always install. Tags look like `v1.15.1-100004`.

## Taking in Absorb's updates

```
git remote add absorb https://github.com/pounat/absorb.git
git fetch absorb main
git merge absorb/main
```

Keep fork changes in new files where possible (`scripts/stacks/`,
`android/app/src/stacks/`, `lib/stacks/`) so merges stay simple.

Everything the app must keep is on a list in `must-keep/list` (2026-12-30), one
file per feature or decision. GitHub checks it on every pull request and blocks
the merge while something is missing, and an Absorb update also gets a report of
what it did to the app's own code. `must-keep/README.md` says how to add an entry
and how to go through that report. Only Hads takes something off the list.

## Build tool safety

`stacks.yml` pins every borrowed GitHub Action to an exact commit (the version
is in the comment), so a moved tag can't change what builds the app.
Its build job, which runs the packages' and build tools' own code, can only
read the repository and only sees the signing passphrase when it builds `main`.
Publishing the release is a separate job that runs none of that code. The build
also runs `flutter analyze` on the fork's code and its tests.
Dependabot (`.github/dependabot.yml`) opens one grouped PR when those tools
have a new version, and security-fix PRs for the Flutter packages. Routine
package updates still come from Absorb. Absorb's own release workflows only
run when started by hand.

## Code scanning

`stacks-sonar.yml` runs a SonarQube Cloud scan (organization `hadsdawson`,
project `hadsdawson_dawsons-stacks-app` (key kept from before the repo was renamed), settings in `sonar-project.properties`)
on every pull request and push to main. It signs in with SonarQube's
secretless analysis, so no token is stored in GitHub. That needs "Enable
secretless analysis for GitHub Actions" turned on under the SonarQube Cloud
organization's Administration > Organization settings > Analysis, and
Automatic Analysis turned off for the project. Coverage comes from the
`test/stacks` tests.
