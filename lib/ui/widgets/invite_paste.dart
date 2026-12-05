import 'package:flutter/services.dart';

import '../../services/listen_together/internet.dart';
import '../../services/web_invites.dart';

/// Turns a pasted invite link (or a whole invite message) into its code, before the field's own filters, which allow
/// only a code's characters, cut it apart.
class InvitePasteFormatter extends TextInputFormatter {
  const InvitePasteFormatter(this.kind);

  final InviteKind kind;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final invite = inviteFromLink(next.text);
    if (invite == null || invite.$1 != kind) return next;
    final code = formatInternetCode(invite.$2);
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }
}
