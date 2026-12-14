import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/youtube_player_api.dart';
import 'package:riflay/services/youtube_video_search.dart';

void main() {
  test('a live stream plays from its HLS playlist only while it is live', () {
    Map<String, dynamic> answer({required bool live}) => {
      'videoDetails': {'isLive': live},
      'streamingData': {'hlsManifestUrl': 'https://manifest.example/master.m3u8'},
    };
    expect(YoutubePlayerApi.liveManifest(answer(live: true)), 'https://manifest.example/master.m3u8');
    expect(YoutubePlayerApi.liveManifest(answer(live: false)), isNull);
    expect(YoutubePlayerApi.liveManifest({}), isNull);
  });

  test("a live master playlist: the better sound, and each height's richest picture", () {
    final live = LiveStream.parse('''
#EXTM3U
#EXT-X-INDEPENDENT-SEGMENTS
#EXT-X-MEDIA:URI="https://a/233.m3u8",TYPE=AUDIO,GROUP-ID="233",NAME="Default",DEFAULT=YES
#EXT-X-MEDIA:URI="https://a/234.m3u8",TYPE=AUDIO,GROUP-ID="234",NAME="Default",DEFAULT=YES
#EXT-X-STREAM-INF:BANDWIDTH=507418,CODECS="avc1.4D4015,mp4a.40.5",RESOLUTION=426x240,AUDIO="233"
https://v/240-low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=591418,CODECS="avc1.4D4015,mp4a.40.2",RESOLUTION=426x240,AUDIO="234"
https://v/240.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=5552610,CODECS="avc1.4D402A,mp4a.40.2",RESOLUTION=1920x1080,FRAME-RATE=60,AUDIO="234"
https://v/1080.m3u8
''')!;
    expect(live.audio, Uri.parse('https://a/234.m3u8'));
    expect(live.videos, {240: Uri.parse('https://v/240.m3u8'), 1080: Uri.parse('https://v/1080.m3u8')});
    expect(LiveStream.parse('#EXTM3U\n'), isNull);
  });

  test("a live chat answer: its messages (emoji, Super Chats), the next token and YouTube's wait", () {
    Map<String, dynamic> item(String kind, Map<String, dynamic> m) => {
      'addChatItemAction': {
        'item': {kind: m},
      },
    };
    final r = YoutubeVideoSearch.parseLiveChat({
      'continuationContents': {
        'liveChatContinuation': {
          'actionPanel': {
            'liveChatMessageInputRenderer': {
              'sendButton': {
                'buttonRenderer': {
                  'serviceEndpoint': {
                    'sendLiveChatMessageEndpoint': {'params': 'send-params'},
                  },
                },
              },
            },
          },
          'continuations': [
            {
              'invalidationContinuationData': {'continuation': 'next-token', 'timeoutMs': 10000},
            },
          ],
          'actions': [
            item('liveChatTextMessageRenderer', {
              'id': 'm1',
              'authorName': {'simpleText': '@viewer'},
              'authorPhoto': {
                'thumbnails': [
                  {'url': 'https://yt3.ggpht.com/a=s32'},
                  {'url': 'https://yt3.ggpht.com/a=s64'},
                ],
              },
              'message': {
                'runs': [
                  {'text': 'hello '},
                  {
                    'emoji': {'emojiId': '😂'},
                  },
                  {
                    'emoji': {
                      'isCustomEmoji': true,
                      'emojiId': 'UC/abc',
                      'shortcuts': [':wave:'],
                    },
                  },
                ],
              },
            }),
            item('liveChatPaidMessageRenderer', {
              'id': 'm2',
              'authorName': {'simpleText': '@fan'},
              'purchaseAmountText': {'simpleText': 'IDR 20,000'},
              'message': {
                'runs': [
                  {'text': 'gg'},
                ],
              },
            }),
            item('liveChatViewerEngagementMessageRenderer', {'id': 'm3'}),
            {'markChatItemAsDeletedAction': {}},
          ],
        },
      },
    });
    expect(r.messages, [
      (id: 'm1', author: '@viewer', text: 'hello 😂:wave:', paid: null, photo: 'https://yt3.ggpht.com/a=s32'),
      (id: 'm2', author: '@fan', text: 'gg', paid: 'IDR 20,000', photo: null),
    ]);
    expect(r.next, 'next-token');
    expect(r.wait, const Duration(seconds: 10));
    expect(r.send, 'send-params');
    // Signed out (or a chat the account may not write in): nothing to send with.
    final none = YoutubeVideoSearch.parseLiveChat({});
    expect(none.messages, isEmpty);
    expect((none.next, none.send), (null, null));
  });
}
