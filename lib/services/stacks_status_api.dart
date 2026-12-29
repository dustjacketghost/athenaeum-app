part of 'api_service.dart';

/// Athenaeum: the reading status of a book, for the player's Status button.
extension StacksStatusApi on BookOrbitApiService {
  /// The book's BookOrbit reading status (for example `reading`), or `unread`
  /// when it has none. Uses the app's short-lived copy of the book's details
  /// unless [fresh] asks the server.
  Future<String> stacksReadStatus(String itemId, {bool fresh = false}) => _stacks(() async {
        final status = ((fresh ? await _stacksFreshDetail(itemId) : await _detail(itemId))['readStatus'] as Map?)?['status'];
        return status is String && status.isNotEmpty ? status : 'unread';
      });

  /// The book's details from the server. They don't go into the app's copy,
  /// which is not kept per account, since they may belong to the account
  /// active before a switch; that copy is only marked as due for a reload
  /// and keeps serving what needs it meanwhile. A status the app wrote
  /// meanwhile makes them a [StaleStatusLook].
  Future<Map<String, dynamic>> _stacksFreshDetail(String itemId) async {
    final writes = BookOrbitApiService._statusWrites[_key(itemId)];
    final d = await _boGet('/books/$itemId') as Map<String, dynamic>;
    if (BookOrbitApiService._statusWrites[_key(itemId)] != writes) throw const StaleStatusLook();
    BookOrbitApiService._detailAt.remove(_key(itemId));
    return d;
  }

  /// Changes a read's dates or outcome, as the pencil on the website's
  /// Reading log does. Returns the book's status afterwards.
  Future<String?> stacksUpdateAttempt(String bookId, int attemptId, Map<String, dynamic> patch) => _stacks(() async {
        await _boPatch('/books/$bookId/reading-attempts/$attemptId', patch);
        return _stacksStatusAfterAttemptChange(bookId);
      });

  /// Deletes a read, as the bin on the website's Reading log does, and
  /// [withSessions] its sessions along with it. Returns the book's status
  /// afterwards.
  Future<String?> stacksDeleteAttempt(String bookId, int attemptId, {bool withSessions = false}) => _stacks(() async {
        await _boDelete('/books/$bookId/reading-attempts/$attemptId${withSessions ? '/with-sessions' : ''}');
        if (withSessions) {
          _forgetListeningStats();
          // The saved place may have gone with it, and its revision too.
          BookOrbitApiService._revisions.remove(_key(bookId));
        }
        return _stacksStatusAfterAttemptChange(bookId);
      });

  /// The website shows the bin only to accounts that may edit book details.
  Future<bool> stacksMayDeleteAttempts() => _can('library_edit_metadata');

  /// A changed read can move the book's status on the server (deleting its
  /// only finished read takes it off Read), so the status is asked again.
  /// Null when the server could not say.
  Future<String?> _stacksStatusAfterAttemptChange(String bookId) async {
    final account = ReadStatusMemory.accountKey();
    _forgetProgress(bookId);
    try {
      final status = ((await _detail(bookId, fresh: true))['readStatus'] as Map?)?['status'];
      final now = status is String && status.isNotEmpty ? status : 'unread';
      ReadStatusMemory.remember(bookId, now, account: account, fetched: true, fresh: true);
      return now;
    } catch (_) {
      // The change went through: only the status to show is unknown.
      ReadStatusMemory.forget(bookId, account: account);
      return null;
    }
  }

  @visibleForTesting
  static Map<String, dynamic>? stacksCachedDetail(String itemId) => BookOrbitApiService._details[itemId];

  /// The account a position save is for, taken before it starts.
  String _stacksStatusAccount() => ReadStatusMemory.accountKey();

  /// BookOrbit took a listening position for [bookId] on [account], which can
  /// move the book to Reading on the server.
  void _stacksPositionSaved(String bookId, String account) =>
      unawaited(StartedStatusCheck.afterListening(this, bookId, account: account));
}
