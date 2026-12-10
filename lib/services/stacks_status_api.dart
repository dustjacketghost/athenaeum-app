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

  /// The book's details from the server. They replace the app's copy only
  /// if the account didn't change meanwhile, since that copy is not kept per
  /// account, and no status was saved meanwhile, which they may predate. A
  /// status the app wrote meanwhile makes them a [StaleStatusLook].
  Future<Map<String, dynamic>> _stacksFreshDetail(String itemId) async {
    final account = ReadStatusMemory.accountKey();
    final saves = ReadStatusMemory.phoneSaves(itemId, account: account);
    final writes = BookOrbitApiService._statusWrites[_key(itemId)];
    final d = await _boGet('/books/$itemId') as Map<String, dynamic>;
    if (BookOrbitApiService._statusWrites[_key(itemId)] != writes) throw const StaleStatusLook();
    if (ReadStatusMemory.accountKey() == account && ReadStatusMemory.phoneSaves(itemId, account: account) == saves) {
      _keepDetail(_key(itemId), d);
    }
    return d;
  }

  /// The account a position save is for, taken before it starts.
  String _stacksStatusAccount() => ReadStatusMemory.accountKey();

  /// BookOrbit took a listening position for [bookId] on [account], which can
  /// move the book to Reading on the server.
  void _stacksPositionSaved(String bookId, String account) =>
      unawaited(StartedStatusCheck.afterListening(this, bookId, account: account));
}
