import '../../services/server_backend.dart';

/// Athenaeum only signs in to BookOrbit servers. The Audiobookshelf code stays
/// so Absorb updates keep merging cleanly; the sign-in screens just stop
/// offering it.
const bookOrbitOnly = true;

/// The backend a sign-in screen should use for [wanted].
ServerBackend signInBackend(ServerBackend wanted) =>
    bookOrbitOnly ? ServerBackend.bookorbit : wanted;

const bookOrbitOnlyMessage = 'Athenaeum only signs in to BookOrbit servers.';
