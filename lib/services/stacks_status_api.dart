part of 'api_service.dart';

/// Athenaeum: the reading status of a book, for the player's Status button.
extension StacksStatusApi on BookOrbitApiService {
  /// The book's BookOrbit reading status (for example `reading`), or `unread`
  /// when it has none. Uses the app's short-lived copy of the book's details
  /// unless [fresh] asks the server.
  Future<String> stacksReadStatus(String itemId, {bool fresh = false}) => _stacks(() async {
        final status = ((await _detail(itemId, fresh: fresh))['readStatus'] as Map?)?['status'];
        return status is String && status.isNotEmpty ? status : 'unread';
      });

  /// The account a position save is for, taken before it starts.
  String _stacksStatusAccount() => ReadStatusMemory.accountKey();

  /// BookOrbit took a listening position for [bookId] on [account], which can
  /// move the book to Reading on the server.
  void _stacksPositionSaved(String bookId, String account) =>
      unawaited(StartedStatusCheck.afterListening(this, bookId, account: account));
}
