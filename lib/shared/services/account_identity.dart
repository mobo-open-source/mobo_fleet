import '../../core/models/appsession.dart';
import '../../core/utils/server_url_utils.dart';

/// Names the account [session] belongs to: server, database and user.
///
/// Stored next to everything kept on the phone for one account, so that it is
/// never shown or sent to another. The user id alone would not do: `admin` is
/// user 2 on nearly every database.
String accountIdentity(AppSessionData session) =>
    '${normalizeServerUrl(session.serverUrl)}'
    '::${session.database}::${session.userId}';
