import 'listen_together/internet.dart';

/// What a code invites to: each has a page on the website and a `riflay://` link the system opens Riflay with.
enum InviteKind { blend, listen, connect }

const _site = 'https://www.riflay.my.id';

/// An invite link on the website: it opens the code in Riflay (`riflay://<kind>?code=...`) or shows where to get it.
/// The code is after the "#", so it never reaches the website's server or its logs.
String webInviteLink(InviteKind kind, String code) =>
    '$_site/${kind.name}#${formatInternetCode(normalizeCode(code) ?? code)}';

final _web = RegExp(r'https://(?:www\.)?riflay\.my\.id/(blend|listen|connect)/?#([A-Za-z0-9-]+)');

/// The invite in a link: `riflay://blend|listen|connect?code=...` or a [webInviteLink], alone or inside a whole
/// message. Null for anything else, a bare code included. Listen together also takes a 6-character Wi-Fi code.
(InviteKind, String)? inviteFromLink(String text) {
  final trimmed = text.trim();
  InviteKind? kind;
  String? raw;
  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.scheme == 'riflay') {
    kind = InviteKind.values.asNameMap()[uri.host];
    raw = uri.queryParameters['code'];
  } else if (_web.firstMatch(trimmed) case final m?) {
    kind = InviteKind.values.asNameMap()[m.group(1)];
    raw = m.group(2);
  }
  if (kind == null || raw == null) return null;
  final code = normalizeCode(raw);
  if (code == null || (kind != InviteKind.listen && code.length != internetCodeLength)) return null;
  return (kind, code);
}
