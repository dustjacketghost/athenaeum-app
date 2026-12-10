import '../../services/server_backend.dart';
import '../../services/setup_link_service.dart';

/// Athenaeum only signs in to BookOrbit servers. The Audiobookshelf code stays
/// so Absorb updates keep merging cleanly; the sign-in screens just stop
/// offering it.
const bookOrbitOnly = true;

/// The backend a sign-in screen should use for [wanted].
ServerBackend signInBackend(ServerBackend wanted) =>
    bookOrbitOnly ? ServerBackend.bookorbit : wanted;

/// Whether a saved account on [backend] may be signed in to.
bool signInAllowed(ServerBackend backend) => !bookOrbitOnly || backend.isBookOrbit;

const bookOrbitOnlyMessage = 'Athenaeum only signs in to BookOrbit servers.';

/// The message for a refused setup link: the BookOrbit-only reason when that
/// is why, else [generic].
String setupLinkErrorMessage(Object error, String generic) =>
    error is SetupLinkException && error.message == bookOrbitOnlyMessage ? bookOrbitOnlyMessage : generic;

/// The BookOrbit-only reason when [text] is a setup link for another
/// kind of server, else null.
String? loginLinkRefusal(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null) return null;
  try {
    SetupLinkService.parseLink(uri);
    return null;
  } on SetupLinkException catch (e) {
    return e.message == bookOrbitOnlyMessage ? bookOrbitOnlyMessage : null;
  }
}

/// The accounts in a setup or backup file this app may sign in to, by server
/// and user name, in the file's order.
List<({String serverUrl, String username})> importedSignIns(List<dynamic>? accounts) => [
      for (final a in accounts ?? const [])
        if (a is Map &&
            a['serverUrl'] is String &&
            a['username'] is String &&
            signInAllowed(ServerBackend.fromKey(a['backend'] as String?)))
          (serverUrl: a['serverUrl'] as String, username: a['username'] as String),
    ];
