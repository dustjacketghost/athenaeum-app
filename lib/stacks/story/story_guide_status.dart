/// A book's story guide status as BookOrbit's `GET books/:id/story-guide`
/// sends it, and what the book page shows for it. Ported from the fork's web
/// app (client/src/features/story-guide/lib/story-guide-presentation.ts),
/// leaving out imports, exports, publishing and deleting, which stay on the web.
library;

int? _int(Object? v) => v is num && v.isFinite ? v.toInt() : null;
double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
Map<String, dynamic>? _map(Object? v) => v is Map<String, dynamic> ? v : null;

class StoryGuideEstimate {
  final int? minutes;
  final double? cost;
  const StoryGuideEstimate({this.minutes, this.cost});

  static StoryGuideEstimate? fromJson(Object? json) {
    final m = _map(json);
    if (m == null) return null;
    return StoryGuideEstimate(minutes: _int(m['minutes']), cost: _num(m['cost']));
  }
}

class StoryGuideCounts {
  final int people, places, terms, ties, summaries;
  const StoryGuideCounts(this.people, this.places, this.terms, this.ties, this.summaries);

  static StoryGuideCounts? fromJson(Object? json) {
    final m = _map(json);
    if (m == null) return null;
    return StoryGuideCounts(_int(m['people']) ?? 0, _int(m['places']) ?? 0, _int(m['terms']) ?? 0,
        _int(m['ties']) ?? 0, _int(m['summaries']) ?? 0);
  }
}

class StoryGuideInfo {
  final DateTime? builtAt;
  final double? coverage;
  final StoryGuideCounts? counts;
  final bool outdated;
  final bool modelsChanged;
  const StoryGuideInfo({this.builtAt, this.coverage, this.counts, this.outdated = false, this.modelsChanged = false});

  static StoryGuideInfo? fromJson(Object? json) {
    final m = _map(json);
    if (m == null) return null;
    return StoryGuideInfo(
      builtAt: DateTime.tryParse(_str(m['builtAt']) ?? '')?.toLocal(),
      coverage: _num(m['coverage']),
      counts: StoryGuideCounts.fromJson(m['counts']),
      outdated: m['outdated'] == true,
      modelsChanged: m['modelsChanged'] == true,
    );
  }
}

class StoryGuideJob {
  final String kind;
  final String state;
  final String? reason;
  final String? cause;
  final bool quota;
  final String? quotaUntil;
  final int? position;
  final String? phase;
  final int? done;
  final int? total;
  final int? minutesLeft;
  final double? overall;
  final double? spentCost;

  const StoryGuideJob({
    required this.kind,
    required this.state,
    this.reason,
    this.cause,
    this.quota = false,
    this.quotaUntil,
    this.position,
    this.phase,
    this.done,
    this.total,
    this.minutesLeft,
    this.overall,
    this.spentCost,
  });

  static StoryGuideJob? fromJson(Object? json) {
    final m = _map(json);
    if (m == null) return null;
    final quota = _map(m['quota']);
    return StoryGuideJob(
      kind: _str(m['kind']) ?? 'build',
      state: _str(m['state']) ?? 'running',
      reason: _str(m['reason']),
      cause: _str(m['cause']),
      quota: m['reason'] == 'quota' || quota != null,
      quotaUntil: quota != null && quota['known'] == true ? _str(quota['until']) : null,
      position: _int(m['position']),
      phase: _str(m['phase']),
      done: _int(m['done']),
      total: _int(m['total']),
      minutesLeft: _int(m['minutesLeft']),
      overall: _num(m['overall']),
      spentCost: _num(m['spentCost']),
    );
  }

  bool get unfinished => state != 'failed';
}

class StoryGuideOffer {
  final String? format;
  final String? title;
  final bool skipped;
  const StoryGuideOffer({this.format, this.title, this.skipped = false});

  static StoryGuideOffer? fromJson(Object? json) {
    final m = _map(json);
    if (m == null) return null;
    final source = _map(m['source']);
    return StoryGuideOffer(format: _str(source?['format']), title: _str(source?['title']), skipped: m['skipped'] == true);
  }
}

class StoryGuideStatus {
  final int? fileId;
  final bool canManage;
  final bool buildAllowed;
  final String? refusal;
  final int? refusalLimit;
  final StoryGuideInfo? guide;
  final StoryGuideJob? job;
  final StoryGuideEstimate? estimate;
  final StoryGuideEstimate? updateEstimate;
  final StoryGuideOffer? offer;

  const StoryGuideStatus({
    this.fileId,
    this.canManage = false,
    this.buildAllowed = false,
    this.refusal,
    this.refusalLimit,
    this.guide,
    this.job,
    this.estimate,
    this.updateEstimate,
    this.offer,
  });

  factory StoryGuideStatus.fromJson(Map<String, dynamic> m) {
    final build = _map(m['build']) ?? const {};
    return StoryGuideStatus(
      fileId: _int(m['fileId']),
      canManage: m['canManage'] == true,
      buildAllowed: build['allowed'] == true,
      refusal: _str(build['reason']),
      refusalLimit: _int(build['limit']),
      guide: StoryGuideInfo.fromJson(m['guide']),
      job: StoryGuideJob.fromJson(m['job']),
      estimate: StoryGuideEstimate.fromJson(m['estimate']),
      updateEstimate: StoryGuideEstimate.fromJson(m['updateEstimate']),
      offer: StoryGuideOffer.fromJson(m['offer']),
    );
  }

  /// Ask again soon: a job is queued or running, or the server is still
  /// reading the book's file.
  bool get changing {
    final state = job?.state;
    if (state != null) return state != 'paused' && state != 'failed';
    return guide == null && !buildAllowed && refusal == 'checking';
  }
}

/// Something the card can ask the server to do.
enum StoryGuideAction { build, update, rebuild, retry, keepBuilding, resume, cancelBuild, dismiss, useOffer, skipOffer }

extension StoryGuideActionLabel on StoryGuideAction {
  String get label => switch (this) {
        StoryGuideAction.build => 'Build story guide',
        StoryGuideAction.update => 'Update',
        StoryGuideAction.rebuild => 'Rebuild from scratch',
        StoryGuideAction.retry => 'Try again',
        StoryGuideAction.keepBuilding => 'Continue',
        StoryGuideAction.resume => 'Resume',
        StoryGuideAction.cancelBuild => 'Cancel build',
        StoryGuideAction.dismiss => 'Dismiss',
        StoryGuideAction.useOffer => "Use the other copy's guide",
        StoryGuideAction.skipOffer => 'Not for this copy',
      };
}

/// What the card shows, top to bottom.
sealed class StoryGuideRow {
  const StoryGuideRow();
}

class StoryGuideReadyRow extends StoryGuideRow {
  final StoryGuideInfo guide;
  const StoryGuideReadyRow(this.guide);
}

class StoryGuideBuildRow extends StoryGuideRow {
  final StoryGuideEstimate? estimate;
  const StoryGuideBuildRow(this.estimate);
}

class StoryGuideCheckingRow extends StoryGuideRow {
  const StoryGuideCheckingRow();
}

class StoryGuideWaitingRow extends StoryGuideRow {
  final String title;
  final int? ahead;
  const StoryGuideWaitingRow(this.title, this.ahead);
}

class StoryGuideProgressRow extends StoryGuideRow {
  final String title;
  final String step;
  final double? fraction;
  final double? overall;
  final int? minutesLeft;
  final double? spentCost;
  const StoryGuideProgressRow(this.title, this.step, this.fraction, this.overall, this.minutesLeft, this.spentCost);
}

class StoryGuideNoticeRow extends StoryGuideRow {
  final String title;
  final String sentence;
  final List<StoryGuideAction> actions;
  final bool settingsHint;
  const StoryGuideNoticeRow(this.title, this.sentence, this.actions, {this.settingsHint = false});
}

class StoryGuideUpdateRow extends StoryGuideRow {
  const StoryGuideUpdateRow();
}

class StoryGuideOfferRow extends StoryGuideRow {
  final StoryGuideOffer offer;
  const StoryGuideOfferRow(this.offer);
}

class StoryGuidePresentation {
  final List<StoryGuideRow> rows;
  final List<StoryGuideAction> menu;
  const StoryGuidePresentation(this.rows, this.menu);

  bool get isEmpty => rows.isEmpty && menu.isEmpty;
}

const _pausedSentences = {
  'budget': "Paused: this month's AI budget is used up.",
  'over-estimate': 'Paused: this build is costing more than expected.',
  'provider-auth': "Paused: the AI provider didn't accept the key.",
  'provider-down': "Paused: the AI provider isn't responding. It'll keep trying.",
  'model-missing': 'Paused: the AI model is no longer available.',
  'slot-empty': 'Paused: no AI model is chosen for story guides.',
  'off': 'Paused: story guides were turned off on this server.',
  'user': 'Paused. It waits until someone resumes it.',
};

const _failedSentences = {
  'cut-short':
      'Stopped: the AI model kept running out of room before finishing its answers. Try a different model for the Fast slot.',
  'requester': 'The person who started this build can no longer build story guides.',
  'source-changed': "This book's file changed during the build.",
  'unreadable': "This book's file couldn't be read.",
};

const _lowCoverageSentences = {
  'refused': 'The AI model refused to work on too much of this book. A different model may work.',
  'filtered': "The AI provider's content filter blocked too much of this book. A different model or provider may work.",
  'invalid-json': "Too many of the AI model's answers couldn't be read. A stronger model may work.",
  'too-long': "Too many of the AI model's answers were cut off before they finished. A different model may work.",
};

const _settingsFixable = {
  'budget', 'provider-auth', 'model-missing', 'slot-empty', 'off', 'too-long', 'low-coverage', 'cut-short', //
};

const _couldNotBuild = "The story guide couldn't be built.";

String _failedSentence(StoryGuideJob job) {
  if (job.quota) return "Stopped: the AI provider's quota stayed used up for too long.";
  if (job.reason == 'low-coverage') {
    return _lowCoverageSentences[job.cause] ?? 'The AI provider refused too much of this book. A different model may work.';
  }
  return _failedSentences[job.reason] ?? _couldNotBuild;
}

String _pausedSentence(StoryGuideJob job) {
  if (job.quota) {
    final until = DateTime.tryParse(job.quotaUntil ?? '')?.toLocal();
    return until == null
        ? "Paused: the AI provider's quota is used up. It'll pick up again once it resets."
        : "Paused until ${_clock(until)}: the AI provider's quota is used up.";
  }
  return _pausedSentences[job.reason] ?? _failedSentence(job);
}

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

String? _refusalSentence(StoryGuideStatus s) => switch (s.refusal) {
      'off' => 'Story guides are turned off on this server.',
      'too-large' => "This book's file is too large for a story guide.",
      'too-short' => 'This book is too short for a story guide.',
      'too-long' => s.refusalLimit == null
          ? "This book is longer than this server's limit."
          : "This book is longer than this server's limit of ${_thousands(s.refusalLimit!)} words.",
      'language' => "Story guides don't support this book's language yet.",
      'unreadable' => "This book's file couldn't be read.",
      null || 'no-text-file' || 'checking' => null,
      _ => _couldNotBuild,
    };

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// The step a running build is on.
String storyGuideStep(StoryGuideJob job) {
  String chapters(String what) {
    final done = job.done, total = job.total;
    if (done == null || total == null || total <= 0) return what;
    return '$what, chapter ${(done + 1).clamp(1, total)} of $total';
  }

  return switch (job.phase) {
    'text' => 'Reading the book',
    'names' || 'merge' => 'Finding names',
    'review' => "Checking who's who",
    'ties' => 'Finding ties',
    'lines' || 'profiles' => chapters('Writing descriptions'),
    'summaries' => chapters('Writing summaries'),
    'assemble' => 'Finishing up',
    _ => 'Building',
  };
}

String _jobTitle(StoryGuideJob job, bool hasGuide) {
  if (!hasGuide) return 'Building the story guide';
  return job.kind == 'rebuild' ? 'Rebuilding the story guide' : 'Updating the story guide';
}

double? _fraction(StoryGuideJob job) {
  final done = job.done, total = job.total;
  if (done == null || total == null || total <= 0) return null;
  return (done / total).clamp(0.0, 1.0);
}

/// What the card shows for [status]. Someone who can't build guides sees a
/// ready guide or one on its way, and nothing else.
StoryGuidePresentation storyGuidePresentation(StoryGuideStatus? status) {
  if (status == null) return const StoryGuidePresentation([], []);
  final guide = status.guide;
  final job = status.job;
  if (!status.canManage) {
    if (guide != null) return StoryGuidePresentation([StoryGuideReadyRow(guide)], const []);
    if (job != null && job.unfinished) {
      return const StoryGuidePresentation([StoryGuideWaitingRow('Building the story guide', null)], []);
    }
    return const StoryGuidePresentation([], []);
  }

  final rows = <StoryGuideRow>[];
  final menu = <StoryGuideAction>[];
  if (guide != null) rows.add(StoryGuideReadyRow(guide));

  if (job != null) {
    final title = _jobTitle(job, guide != null);
    switch (job.state) {
      case 'queued':
        final ahead = job.position != null && job.position! - 1 > 0 ? job.position! - 1 : null;
        rows.add(StoryGuideWaitingRow(title, ahead));
        menu.add(StoryGuideAction.cancelBuild);
      case 'paused':
        final overEstimate = job.reason == 'over-estimate';
        final userPause = job.reason == 'user';
        final proceed = overEstimate
            ? StoryGuideAction.keepBuilding
            : userPause
                ? StoryGuideAction.resume
                : StoryGuideAction.retry;
        rows.add(StoryGuideNoticeRow(
          title,
          _pausedSentence(job),
          overEstimate || userPause ? [proceed, StoryGuideAction.cancelBuild] : [StoryGuideAction.retry],
          settingsHint: !job.quota && _settingsFixable.contains(job.reason),
        ));
        menu.addAll([proceed, StoryGuideAction.cancelBuild]);
      case 'failed':
        rows.add(StoryGuideNoticeRow(
          title,
          _failedSentence(job),
          const [StoryGuideAction.retry, StoryGuideAction.dismiss],
          settingsHint: !job.quota && _settingsFixable.contains(job.reason),
        ));
        menu.addAll([StoryGuideAction.retry, StoryGuideAction.dismiss]);
      default:
        rows.add(StoryGuideProgressRow(
            title, storyGuideStep(job), _fraction(job), job.overall?.clamp(0.0, 1.0), job.minutesLeft, job.spentCost));
        menu.add(StoryGuideAction.cancelBuild);
    }
  } else if (guide == null && status.offer != null && !status.offer!.skipped) {
    rows.add(StoryGuideOfferRow(status.offer!));
    menu.add(StoryGuideAction.useOffer);
    if (status.buildAllowed) menu.add(StoryGuideAction.build);
  } else if (guide == null) {
    if (status.buildAllowed) {
      rows.add(StoryGuideBuildRow(status.estimate));
      menu.add(StoryGuideAction.build);
    } else if (status.refusal == 'checking') {
      rows.add(const StoryGuideCheckingRow());
    } else {
      final sentence = _refusalSentence(status);
      if (sentence != null) {
        rows.add(StoryGuideNoticeRow('Story guide', sentence, const [],
            settingsHint: _settingsFixable.contains(status.refusal)));
      }
    }
  } else if (status.buildAllowed) {
    if (guide.outdated || guide.modelsChanged) {
      rows.add(const StoryGuideUpdateRow());
      menu.add(StoryGuideAction.update);
    }
    menu.add(StoryGuideAction.rebuild);
  }
  return StoryGuidePresentation(rows, menu);
}

/// "About 12 minutes and $0.40", or null when the server knows neither.
String? storyGuideEstimateText(StoryGuideEstimate? e) {
  if (e == null) return null;
  final cost = e.cost != null && e.cost! > 0 ? formatDollars(e.cost!) : null;
  final minutes = e.minutes;
  if (minutes == null) return cost == null ? null : 'About $cost';
  final time = 'About $minutes minute${minutes == 1 ? '' : 's'}';
  return cost == null ? time : '$time and $cost';
}

String formatDollars(double v) => v < 0.01 ? 'under \$0.01' : '\$${v.toStringAsFixed(2)}';
