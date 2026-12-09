part of 'api_service.dart';

/// Athenaeum: the reading status of a book, for the player's Status button.
extension StacksStatusApi on BookOrbitApiService {
  /// The book's BookOrbit reading status (for example `reading`), or `unread`
  /// when it has none. Uses the app's short-lived copy of the book's details.
  Future<String> stacksReadStatus(String itemId) => _stacks(() async {
        final status = ((await _detail(itemId))['readStatus'] as Map?)?['status'];
        return status is String && status.isNotEmpty ? status : 'unread';
      });
}
