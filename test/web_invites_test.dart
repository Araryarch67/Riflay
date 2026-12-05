import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/connect/connect_channel.dart';
import 'package:riflay/services/incoming_links.dart';
import 'package:riflay/services/listen_together/qr_code.dart';
import 'package:riflay/services/web_invites.dart';
import 'package:riflay/ui/widgets/invite_paste.dart';

void main() {
  test('every invite kind round-trips through its website link and its riflay:// link', () {
    for (final kind in InviteKind.values) {
      final link = webInviteLink(kind, 'abcde-fghjk');
      expect(link, 'https://www.riflay.my.id/${kind.name}#ABCDE-FGHJK');
      expect(inviteFromLink(link), (kind, 'ABCDEFGHJK'));
      expect(inviteFromLink('Come along: $link'), (kind, 'ABCDEFGHJK'));
      expect(inviteFromLink('riflay://${kind.name}?code=ABCDEFGHJK'), (kind, 'ABCDEFGHJK'));
      expect(IncomingLinks.isLink('riflay://${kind.name}?code=ABCDEFGHJK'), isTrue);
    }
  });

  test('only Listen together takes a Wi-Fi code; bare codes and other sites are not links', () {
    expect(inviteFromLink('riflay://listen?code=ABCDEF'), (InviteKind.listen, 'ABCDEF'));
    expect(inviteFromLink('https://riflay.my.id/listen#ABC-DEF'), (InviteKind.listen, 'ABCDEF'));
    expect(inviteFromLink('riflay://blend?code=ABCDEF'), isNull);
    expect(inviteFromLink('riflay://connect?code=ABCDEF'), isNull);
    expect(inviteFromLink('ABCDEFGHJK'), isNull);
    expect(inviteFromLink('riflay://other?code=ABCDEFGHJK'), isNull);
    expect(inviteFromLink('https://evil.example/listen#ABCDEFGHJK'), isNull);
    expect(IncomingLinks.isLink('ABCDEFGHJK'), isFalse);
  });

  test('Connect takes a pasted invite where its code goes', () {
    // A Listen together QR stays the bare code: the page's code field takes the link instead.
    expect(listenCodeFromQr(webInviteLink(InviteKind.listen, 'ABCDEFGHJK')), isNull);
    expect(connectCodeFrom(webInviteLink(InviteKind.connect, 'ABCDEFGHJK')), 'ABCDEFGHJK');
    expect(connectCodeFrom('riflay://connect?code=ABCDEFGHJK'), 'ABCDEFGHJK');
  });

  test("a pasted invite becomes its code before the field's filters cut it apart", () {
    const listen = InvitePasteFormatter(InviteKind.listen);
    TextEditingValue paste(InvitePasteFormatter f, String text) =>
        f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text));
    expect(paste(listen, 'Listen with me: https://www.riflay.my.id/listen#ABCDE-FGHJK').text, 'ABCDE-FGHJK');
    expect(paste(listen, 'riflay://listen?code=ABCDEF').text, 'ABCDEF');
    // Typing, or another feature's link, is left alone.
    expect(paste(listen, 'ABC').text, 'ABC');
    expect(
      paste(listen, 'https://www.riflay.my.id/blend#ABCDE-FGHJK').text,
      'https://www.riflay.my.id/blend#ABCDE-FGHJK',
    );
    expect(
      paste(const InvitePasteFormatter(InviteKind.connect), 'riflay://connect?code=ABCDEFGHJK').text,
      'ABCDE-FGHJK',
    );
  });
}
