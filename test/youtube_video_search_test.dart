import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/youtube_video_search.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Video video(String id, String title, String author, Duration? duration, {bool live = false}) => Video(
  VideoId(id),
  title,
  author,
  ChannelId('UCuAXFkgsw1L7xaCfnd5JJOw'),
  null,
  null,
  null,
  '',
  duration,
  ThumbnailSet(id),
  null,
  const Engagement(0, null, null),
  live,
);

void main() {
  test("a channel's page: its header, and its videos under its name (not their views)", () {
    final page = YoutubeVideoSearch.parseChannel({
      'metadata': {
        'channelMetadataRenderer': {
          'title': 'Levelup iD',
          'avatar': {
            'thumbnails': [
              {'url': 'https://yt3/a=s88'},
              {'url': 'https://yt3/a=s900'},
            ],
          },
        },
      },
      'header': {
        'pageHeaderRenderer': {
          'content': {
            'pageHeaderViewModel': {
              'banner': {
                'imageBannerViewModel': {
                  'image': {
                    'sources': [
                      {'url': 'https://yt3/banner=w1060'},
                    ],
                  },
                },
              },
              'metadata': {
                'contentMetadataViewModel': {
                  'metadataRows': [
                    {
                      'metadataParts': [
                        {
                          'text': {'content': '@LevelupId'},
                        },
                      ],
                    },
                    {
                      'metadataParts': [
                        {
                          'text': {'content': '474K subscribers'},
                        },
                        {
                          'text': {'content': '1.2K videos'},
                        },
                      ],
                    },
                  ],
                },
              },
            },
          },
        },
      },
      'contents': [
        {
          'richItemRenderer': {
            'content': {
              'lockupViewModel': {
                'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
                'contentId': 'E02Hngge0zI',
                'contentImage': {
                  'thumbnailViewModel': {
                    'overlays': [
                      {
                        'thumbnailBottomOverlayViewModel': {
                          'badges': [
                            {
                              'thumbnailBadgeViewModel': {'text': '7:01'},
                            },
                          ],
                        },
                      },
                    ],
                  },
                },
                'metadata': {
                  'lockupMetadataViewModel': {
                    'title': {'content': 'Install FydeOS'},
                    'metadata': {
                      'contentMetadataViewModel': {
                        'metadataRows': [
                          {
                            'metadataParts': [
                              {
                                'text': {'content': '20K views'},
                              },
                              {
                                'text': {'content': '3 days ago'},
                              },
                            ],
                          },
                        ],
                      },
                    },
                  },
                },
              },
            },
          },
        },
        {
          'continuationItemRenderer': {
            'continuationEndpoint': {
              'continuationCommand': {'token': 'more'},
            },
          },
        },
      ],
    });
    expect(page.name, 'Levelup iD');
    expect(page.avatar, 'https://yt3/a=s900');
    expect(page.banner, 'https://yt3/banner=w1060');
    expect(page.subscribers, '474K subscribers');
    expect(page.handle, '@LevelupId');
    expect(page.videoCount, '1.2K videos');
    expect(YoutubeVideoSearch.facts['E02Hngge0zI'], '20K views · 3 days ago');
    expect(page.next, 'more');
    expect(page.videos.single.videoId, 'E02Hngge0zI');
    expect(page.videos.single.artist, 'Levelup iD');
    expect(page.videos.single.duration, const Duration(minutes: 7, seconds: 1));
  });

  test('a members-only video is noted from its badge', () {
    YoutubeVideoSearch.membersOnly.clear();
    YoutubeVideoSearch.parseWebVideos({
      'contents': [
        {
          'videoRenderer': {
            'videoId': 'member00001',
            'title': {'simpleText': 'For members'},
            'lengthText': {'simpleText': '3:00'},
            'badges': [
              {
                'metadataBadgeRenderer': {'style': 'BADGE_STYLE_TYPE_MEMBERS_ONLY', 'label': 'Members only'},
              },
            ],
          },
        },
        {
          'videoRenderer': {
            'videoId': 'everyone001',
            'title': {'simpleText': 'For everyone'},
            'lengthText': {'simpleText': '3:00'},
          },
        },
      ],
    });
    expect(YoutubeVideoSearch.membersOnly, {'member00001'});
  });

  test('search hits become streamable songs', () {
    final tracks = YoutubeVideoSearch.toTracks([
      video('dQw4w9WgXcQ', 'Never Gonna Give You Up', 'Rick Astley', const Duration(minutes: 3, seconds: 33)),
    ]);
    expect(tracks, hasLength(1));
    final t = tracks.single;
    expect(t.videoId, 'dQw4w9WgXcQ');
    expect(t.id, 'yt:dQw4w9WgXcQ');
    expect(t.title, 'Never Gonna Give You Up');
    expect(t.artist, 'Rick Astley');
    expect(t.duration, const Duration(minutes: 3, seconds: 33));
    expect(t.artworkUrl, 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg');
  });

  test('live streams, Shorts and lengthless hits are left out', () {
    final tracks = YoutubeVideoSearch.toTracks([
      video('aaaaaaaaaaa', 'Lofi radio', 'Chill', null, live: true),
      video('bbbbbbbbbbb', 'Live with length', 'Chill', const Duration(hours: 1), live: true),
      video('ccccccccccc', 'A short #shorts', 'Someone', const Duration(seconds: 30)),
      video('ddddddddddd', 'Exactly a minute #short', 'Someone', const Duration(seconds: 60)),
      video('eeeeeeeeeee', 'No length', 'Someone', null),
      video('fffffffffff', 'Real video', 'Someone', const Duration(minutes: 4)),
    ]);
    expect(tracks.map((t) => t.videoId), ['fffffffffff']);
  });

  test('order is kept', () {
    final tracks = YoutubeVideoSearch.toTracks([
      for (final (i, id) in ['aaaaaaaaaa1', 'aaaaaaaaaa2', 'aaaaaaaaaa3'].indexed)
        video(id, 'Song $i', 'Artist', const Duration(minutes: 3)),
    ]);
    expect(tracks.map((t) => t.title), ['Song 0', 'Song 1', 'Song 2']);
  });

  Video withText(String id, String title, Duration d, {String description = ''}) => Video(
    VideoId(id),
    title,
    'Someone',
    ChannelId('UCuAXFkgsw1L7xaCfnd5JJOw'),
    null,
    null,
    null,
    description,
    d,
    ThumbnailSet(id),
    null,
    const Engagement(0, null, null),
    false,
  );

  test('short songs are kept; only results tagged #shorts are hidden', () {
    final tracks = YoutubeVideoSearch.toTracks([
      withText('aaaaaaaaaa1', 'A 45 second song', d45),
      withText('aaaaaaaaaa2', 'Funny cat #shorts', d45),
      withText('aaaaaaaaaa3', 'Dance', d45, description: 'follow me #Shorts #fyp'),
      withText('aaaaaaaaaa4', 'Trick #YouTubeShorts', d45),
      withText('aaaaaaaaaa5', 'Long with #shorts tag', const Duration(minutes: 3)),
      withText('aaaaaaaaaa6', 'Shorts of the year (words only)', d45),
    ]);
    expect(tracks.map((t) => t.videoId), ['aaaaaaaaaa1', 'aaaaaaaaaa5', 'aaaaaaaaaa6']);
  });

  test("YouTube's WEB answers: their videos in order, each once, live streams too, without channels or Shorts", () {
    Map<String, dynamic> video(String id, String title, String? length) => {
      'videoRenderer': {
        'videoId': id,
        'title': {
          'runs': [
            {'text': title},
          ],
        },
        'ownerText': {
          'runs': [
            {'text': 'Windah Basudara'},
          ],
        },
        'lengthText': ?(length == null ? null : {'simpleText': length}),
        'viewCountText': {'simpleText': '678,618 views'},
        'publishedTimeText': {'simpleText': 'Streamed 4 hours ago'},
      },
    };
    // How `next` lists the videos beside one, and how home feeds come.
    Map<String, dynamic> lockup(String id, String title, String badge) => {
      'lockupViewModel': {
        'contentId': id,
        'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
        'contentImage': {
          'thumbnailViewModel': {
            'overlays': [
              {
                'thumbnailBottomOverlayViewModel': {
                  'badges': [
                    {
                      'thumbnailBadgeViewModel': {'text': badge},
                    },
                  ],
                },
              },
            ],
          },
        },
        'metadata': {
          'lockupMetadataViewModel': {
            'title': {'content': title},
            'metadata': {
              'contentMetadataViewModel': {
                'metadataRows': [
                  {
                    'metadataParts': [
                      {
                        'text': {'content': 'Windah Basudara'},
                      },
                      {
                        'text': {'content': '538K'},
                      },
                    ],
                  },
                ],
              },
            },
          },
        },
      },
    };
    final page = YoutubeVideoSearch.parseWebVideos({
      'contents': {
        'twoColumnSearchResultsRenderer': {
          'primaryContents': {
            'sectionListRenderer': {
              'contents': [
                {
                  'itemSectionRenderer': {
                    'contents': [
                      video('long0000001', 'A stream, saved', '1:58:25'),
                      {
                        'channelRenderer': {'channelId': 'UC'},
                      },
                      {
                        'shelfRenderer': {
                          'content': {
                            'verticalListRenderer': {
                              'items': [video('shelf000001', 'Shelf', '3:00')],
                            },
                          },
                        },
                      },
                      video('live0000001', 'Live now', null),
                      video('short000001', 'Funny #shorts', '0:41'),
                      video('song0000001', 'A song', '3:33'),
                      video('song0000001', 'The same song again', '3:33'),
                      lockup('related0001', 'Up next', '29:44'),
                      lockup('livelockup1', 'Live beside it', 'LIVE'),
                    ],
                  },
                },
                {
                  'continuationItemRenderer': {
                    'continuationEndpoint': {
                      'continuationCommand': {'token': 'next-page'},
                    },
                  },
                },
              ],
            },
          },
        },
      },
    });
    // A lengthless video not marked live (a premiere yet to come) is left out.
    expect(page.tracks.map((t) => t.videoId), [
      'long0000001',
      'shelf000001',
      'song0000001',
      'related0001',
      'livelockup1',
    ]);
    final related = page.tracks[3];
    expect(related.title, 'Up next');
    expect(related.artist, 'Windah Basudara');
    expect(related.duration, const Duration(minutes: 29, seconds: 44));
    expect(page.tracks.last.duration, isNull);
    expect(page.tracks.first.duration, const Duration(hours: 1, minutes: 58, seconds: 25));
    expect(page.tracks.first.artist, 'Windah Basudara');
    expect(page.next, 'next-page');
  });

  test("a watch page's channel, subscription, live state and live chat", () {
    final info = YoutubeVideoSearch.parseWatchInfo({
      'contents': {
        'videoPrimaryInfoRenderer': {
          'viewCount': {
            'videoViewCountRenderer': {'isLive': true},
          },
        },
        'videoSecondaryInfoRenderer': {
          'owner': {
            'videoOwnerRenderer': {
              'title': {
                'runs': [
                  {'text': 'A Channel'},
                ],
              },
              'subscriberCountText': {'simpleText': '39.6K subscribers'},
            },
          },
          'subscribeButton': {
            'subscribeButtonRenderer': {'subscribed': true, 'channelId': 'UCchannel'},
          },
        },
      },
      'conversationBar': {
        'liveChatRenderer': {
          'continuations': [
            {
              'reloadContinuationData': {'continuation': 'chat-token'},
            },
          ],
        },
      },
    });
    expect(info, (
      channelId: 'UCchannel',
      channel: 'A Channel',
      subscribers: '39.6K subscribers',
      subscribed: true,
      live: true,
      chat: 'chat-token',
    ));
    final none = YoutubeVideoSearch.parseWatchInfo({});
    expect((none.channelId, none.subscribed, none.live, none.chat), (null, false, false, null));
  });
}

const d45 = Duration(seconds: 45);
