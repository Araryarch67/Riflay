import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/blend_session.dart';
import 'package:riflay/services/incoming_links.dart';
import 'package:riflay/services/listen_together/internet.dart';
import 'package:riflay/services/listen_together/protocol.dart';

SharedTrack _track(String id, String title, String artist, {int durationSec = 200}) =>
    SharedTrack(videoId: id, title: title, artist: artist, durationMs: durationSec * 1000);

void main() {
  group('BlendEngine', () {
    test('deduplicates fuzzy cross-upload YouTube matches and detects shared songs', () {
      final mine = BlendPlaylistPayload(
        userName: 'Ararya',
        playlistName: 'J-Pop Mix',
        tracks: [
          _track('vid1', 'Idol (Official Music Video)', 'YOASOBI'),
          _track('vid2', 'Racing Into the Night', 'YOASOBI'),
          _track('vid3', 'Kick Back', 'Kenshi Yonezu'),
        ],
      );
      final partner = BlendPlaylistPayload(
        userName: 'Asta',
        playlistName: 'Anime Vibes',
        tracks: [
          _track('vid999', 'Idol (Audio)', 'YOASOBI - Topic'),
          _track('vid4', 'Monster', 'YOASOBI'),
          _track('vid5', 'Unravel', 'TK from Ling tosite sigure'),
        ],
      );

      final result = BlendEngine.compute(mine: mine, partner: partner);

      // "Idol" with different videoIds should merge into 1 shared track
      expect(result.sharedTracks.length, 1);
      expect(result.sharedTracks.first.title, contains('Idol'));
      // Total unique tracks = 1 shared + 2 mine + 2 partner = 5
      expect(result.entries.length, 5);
      // YOASOBI should be detected as a shared artist
      expect(result.sharedArtists, contains('YOASOBI'));
      // Monster & Racing Into the Night should be tagged as mutual-artist picks
      expect(result.mutualArtistPickCount, 2);
      expect(result.matchPercent, greaterThanOrEqualTo(50));
    });

    test('enforces artist cooldown and balanced owner alternation', () {
      final mine = BlendPlaylistPayload(
        userName: 'Ararya',
        playlistName: 'Mine',
        tracks: [
          _track('m1', 'Song A1', 'Artist A'),
          _track('m2', 'Song A2', 'Artist A'),
          _track('m3', 'Song A3', 'Artist A'),
          _track('m4', 'Song B1', 'Artist B'),
          _track('m5', 'Song C1', 'Artist C'),
        ],
      );
      final partner = BlendPlaylistPayload(
        userName: 'Asta',
        playlistName: 'Partner',
        tracks: [
          _track('p1', 'Song D1', 'Artist D'),
          _track('p2', 'Song E1', 'Artist E'),
          _track('p3', 'Song F1', 'Artist F'),
          _track('p4', 'Song G1', 'Artist G'),
          _track('p5', 'Song H1', 'Artist H'),
        ],
      );

      final result = BlendEngine.compute(mine: mine, partner: partner);
      expect(result.entries.length, 10);

      // No back-to-back same artist when plenty of other artists exist
      for (var i = 1; i < result.entries.length; i++) {
        expect(
          result.entries[i].track.artist,
          isNot(result.entries[i - 1].track.artist),
          reason: 'Back-to-back artist at index $i',
        );
      }

      // First 6 tracks should be balanced (at least 2 from each side)
      final first6 = result.entries.take(6);
      expect(first6.where((e) => e.owner == BlendOwner.mine).length, greaterThanOrEqualTo(2));
      expect(first6.where((e) => e.owner == BlendOwner.partner).length, greaterThanOrEqualTo(2));
    });

    test('supports live mode switching and deterministic remix', () {
      final mine = BlendPlaylistPayload(
        userName: 'Ararya',
        playlistName: 'A',
        tracks: [
          _track('s1', 'Shared Hit', 'Shared Artist'),
          _track('m1', 'Unique Mine 1', 'Only Mine'),
          _track('m2', 'Mutual Mine', 'Shared Artist'),
        ],
      );
      final partner = BlendPlaylistPayload(
        userName: 'Asta',
        playlistName: 'B',
        tracks: [
          _track('s1', 'Shared Hit', 'Shared Artist'),
          _track('p1', 'Unique Partner 1', 'Only Partner'),
          _track('p2', 'Mutual Partner', 'Shared Artist'),
        ],
      );

      final smart = BlendEngine.compute(mine: mine, partner: partner, mode: BlendMode.smart);
      final discovery = smart.remix(mode: BlendMode.discovery);
      final harmony = smart.remix(mode: BlendMode.harmony);

      expect(smart.entries.length, 5);
      expect(discovery.entries.length, 5);
      expect(harmony.entries.length, 5);
      // In harmony mode, shared track leads; in discovery mode, a unique artist leads
      expect(harmony.entries.first.owner, BlendOwner.both);
      expect(discovery.entries.first.owner, isNot(BlendOwner.both));
    });

    test('reads a Blend code from a web invite link or a whole invite message', () {
      final link = blendWebLink('abcde-fghjk');
      expect(link, 'https://www.riflay.my.id/blend#ABCDE-FGHJK');
      expect(blendCodeFromQr(link), 'ABCDEFGHJK');
      expect(blendCodeFromQr("Let's make a Blend of our music on Riflay: $link"), 'ABCDEFGHJK');
      expect(blendCodeFromQr('https://riflay.my.id/blend#abcdefghjk'), 'ABCDEFGHJK');
      expect(blendCodeFromQr('https://www.riflay.my.id/blend#ABCDE'), isNull);
      expect(blendCodeFromQr('https://evil.example/blend#ABCDE-FGHJK'), isNull);
      // Opened from outside (the website's button, a command line): links only, never a bare word.
      expect(blendCodeFromLink('riflay://blend?code=ABCDE-FGHJK'), 'ABCDEFGHJK');
      expect(blendCodeFromLink(link), 'ABCDEFGHJK');
      expect(blendCodeFromLink('ABCDEFGHJK'), isNull);
      expect(IncomingLinks.isLink('riflay://blend?code=ABCDEFGHJK'), isTrue);
      expect(IncomingLinks.isLink('ABCDEFGHJK'), isFalse);
    });

    test('parses Blend QR payloads and raw codes cleanly', () {
      final qr = blendQrPayload('ABCDE-FGHJK');
      expect(qr, startsWith('riflay://blend?code='));
      expect(blendCodeFromQr(qr), isNotNull);
    });
  });

  group('Public broker security hardening', () {
    test('InternetReplayGuard blocks replayed encrypted packets', () {
      final keys = InternetRoomKeys.fromStretchedSecret(
        utf8.encode('ABCDE-FGHJK'),
        label: 'riflay-blend-v1',
        base: 'riflay/b1',
        iterations: 1000,
      );
      final guard = InternetReplayGuard();
      final topic = keys.topic('join');
      final ciphertext = InternetCrypto.encrypt(keys.key, topic, 'hello');

      expect(InternetCrypto.decrypt(keys.key, topic, ciphertext, replayGuard: guard)?.message, 'hello');
      // Exact replay of the same ciphertext/nonce must be dropped
      expect(InternetCrypto.decrypt(keys.key, topic, ciphertext, replayGuard: guard), isNull);
    });

    test('InternetCrypto drops oversized payloads before decryption', () {
      final keys = InternetRoomKeys.of('ABCDE-FGHJK');
      final oversized = Uint8List(maxInternetCiphertextBytes + 1);
      expect(InternetCrypto.decrypt(keys.key, keys.presenceTopic, oversized), isNull);
    });

    test('SharedTrack.fromJson rejects invalid videoIds and non-HTTPS artwork URLs', () {
      expect(SharedTrack.fromJson({'videoId': '../evil', 'title': 'X', 'artist': 'Y'}), isNull);
      final safe = SharedTrack.fromJson({
        'videoId': 'dQw4w9WgXcQ',
        'title': 'Song',
        'artist': 'Artist',
        'artworkUrl': 'file:///etc/passwd',
      });
      expect(safe, isNotNull);
      expect(safe!.artworkUrl, isNull);
    });
  });
}
