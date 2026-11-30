import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:ypi/ypi.dart';

void main() {
  Map<String, dynamic> loadFixtureMap(String name) {
    final file = File('testing/$name');
    expect(file.existsSync(), isTrue, reason: 'Fixture $name should exist');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  test('parses the real home feed fixture', () {
    final response = NetworkYouTubeBrowseResponse.fromJson(
      loadFixtureMap('home_feed.json'),
    );
    expect(response.responseContext, isNotNull);
  });

  test('parses the real video search fixture into typed renderers', () {
    final response = NetworkYouTubeVideoSearchResponse.fromJson(
      loadFixtureMap('search_video.json'),
    );
    final sections = response
        .contents!
        .twoColumnSearchResultsRenderer!
        .primaryContents!
        .sectionListRenderer!
        .contents;
    expect(sections, isNotEmpty);
    expect(sections.whereType<NetworkYouTubeItemSectionRenderer>(), isNotEmpty);
    expect(sections.whereType<NetworkYouTubeContinuationSection>(), isNotEmpty);
  });

  test('parses the real channel search fixture into typed renderers', () {
    final response = NetworkYouTubeChannelSearchResponse.fromJson(
      loadFixtureMap('search_channel.json'),
    );
    final sections = response
        .contents!
        .twoColumnSearchResultsRenderer!
        .primaryContents!
        .sectionListRenderer!
        .contents;
    expect(sections, isNotEmpty);
    expect(sections.whereType<NetworkYouTubeItemSectionRenderer>(), isNotEmpty);

    // The channel-filtered response can still carry playlist lockups. This
    // fixture was captured from the live endpoint rather than hand-authored,
    // so the shared search parser is covered by the channel response too.
    final playlists = sections
        .whereType<NetworkYouTubeItemSectionRenderer>()
        .expand((section) => section.contents)
        .whereType<NetworkYouTubePlaylistSearchItem>()
        .toList();
    expect(playlists, isNotEmpty);
    expect(
      playlists.every((item) => item.renderer.playlistId.startsWith('PL')),
      isTrue,
    );
  });

  test('parses the real playlist search fixture into typed lockups', () {
    final response = NetworkYouTubePlaylistSearchResponse.fromJson(
      loadFixtureMap('search_playlist.json'),
    );
    final sections = response
        .contents!
        .twoColumnSearchResultsRenderer!
        .primaryContents!
        .sectionListRenderer!
        .contents;
    expect(sections, isNotEmpty);
    expect(sections.whereType<NetworkYouTubeItemSectionRenderer>(), isNotEmpty);
    expect(sections.whereType<NetworkYouTubeContinuationSection>(), isNotEmpty);
    final playlists = sections
        .whereType<NetworkYouTubeItemSectionRenderer>()
        .expand((section) => section.contents)
        .whereType<NetworkYouTubePlaylistSearchItem>()
        .toList();
    expect(playlists, isNotEmpty);

    final first = playlists.first.renderer;
    expect(first.playlistId, 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ');
    expect(first.title, 'Flutter Tutorial for Beginners');
    expect(first.videoCountText, isNotNull);
    expect(first.owner?.text.value, 'Net Ninja');
    expect(first.owner?.browseId, 'UCW5YeuERMmlnqo4oq8vwUpg');
    expect(first.thumbnail?.thumbnails, isNotEmpty);
    expect(first.thumbnail?.thumbnails.first.url, isNotNull);

    for (final item in playlists) {
      expect(item.renderer.playlistId, startsWith('PL'));
    }
  });

  test('non-playlist lockups are dropped rather than mis-typed', () {
    const lockup = {
      'lockupViewModel': {
        'contentId': 'dQw4w9WgXcQ',
        'metadata': {
          'lockupMetadataViewModel': {
            'title': {'content': 'Not a playlist'},
          },
        },
      },
    };
    final section = NetworkYouTubeItemSectionRenderer.fromJson({
      'itemSectionRenderer': {
        'contents': [lockup],
      },
    });
    expect(section.contents, isEmpty);
  });

  test('parses the real channel browse fixture into lockup items', () {
    final response = NetworkYouTubeBrowseResponse.fromJson(
      loadFixtureMap('browse.json'),
    );

    // The channel ID is not in the header renderer YouTube now returns; it
    // lives in `metadata.channelMetadataRenderer.externalId`.
    expect(response.header?.channelId, 'UCuAXFkgsw1L7xaCfnd5JJOw');
    expect(response.header?.title, 'Rick Astley');
    expect(response.channelMetadata?.channelId, 'UCuAXFkgsw1L7xaCfnd5JJOw');
    expect(response.channelMetadata?.title, 'Rick Astley');
    expect(response.channelMetadata?.description, isNotEmpty);
    expect(response.channelMetadata?.avatar?.thumbnails, isNotEmpty);
    // 用户看到并用来搜索的是句柄，不是频道 ID。
    expect(
      response.channelMetadata?.vanityUrl,
      'http://www.youtube.com/@RickAstleyYT',
    );

    expect(response.tabs, hasLength(8));
    expect(response.tabs.where((tab) => tab.selected).map((tab) => tab.title), [
      '视频',
    ]);

    // A 2026 channel grid carries 30 lockups; the previous implementation
    // expected `videoRenderer` and produced an empty list here.
    expect(response.items, hasLength(30));
    final first = response.items.first;
    expect(first.contentId, 'PXC_PYeB6F8');
    expect(first.contentType, 'LOCKUP_CONTENT_TYPE_VIDEO');
    expect(
      first.title,
      'Rick Astley - Angels On My Side (Live at The O2, London, April 2026)',
    );
    expect(first.metadataRows, ['10万次观看', '3个月前']);
    expect(first.thumbnail?.thumbnails, isNotEmpty);
    expect(first.thumbnail?.thumbnails.first.url, contains('PXC_PYeB6F8'));

    for (final item in response.items) {
      expect(item.contentId, isNotEmpty);
      expect(item.title, isNotNull);
    }

    expect(response.continuationToken, isNotNull);
  });

  test('keeps the entries a continuation page returns', () {
    // A continuation response holds the same `richItemRenderer` entries the
    // grid came from, wrapped in `appendContinuationItemsAction`. Reading only
    // sections there kept the token and dropped every entry.
    final response = NetworkYouTubeBrowseResponse.fromJson(
      loadFixtureMap('browse_continuation.json'),
    );

    expect(response.items, hasLength(30));
    expect(response.items.first.contentId, isNotEmpty);
    expect(response.items.first.title, isNotNull);
    expect(response.items.any((item) => item.metadataRows.isNotEmpty), isTrue);
  });

  test('an unrecognized tab renderer does not discard the other tabs', () {
    final response = NetworkYouTubeBrowseResponse.fromJson(<String, dynamic>{
      'metadata': <String, dynamic>{
        'channelMetadataRenderer': <String, dynamic>{'externalId': 'UC_X'},
      },
      'contents': <String, dynamic>{
        'twoColumnBrowseResultsRenderer': <String, dynamic>{
          'tabs': <Map<String, dynamic>>[
            <String, dynamic>{'someFutureTabRenderer': <String, dynamic>{}},
            <String, dynamic>{
              'tabRenderer': <String, dynamic>{
                'title': '视频',
                'content': <String, dynamic>{
                  'richGridRenderer': <String, dynamic>{
                    'contents': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'richItemRenderer': <String, dynamic>{
                          'content': <String, dynamic>{
                            'lockupViewModel': <String, dynamic>{
                              'contentId': 'PXC_SURVIVES',
                              'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
                              'metadata': <String, dynamic>{
                                'lockupMetadataViewModel': <String, dynamic>{
                                  'title': <String, dynamic>{'content': 'Kept'},
                                },
                              },
                            },
                          },
                        },
                      },
                    ],
                  },
                },
              },
            },
          ],
        },
      },
    });

    // YouTube introduces new tab shapes; one of them must not take the video
    // entries the remaining tabs already yielded down with it.
    expect(response.tabs.map((tab) => tab.title), ['视频']);
    expect(response.items.map((item) => item.contentId), ['PXC_SURVIVES']);
  });
  test(
    'a lockup without a content ID is dropped, and its neighbours survive',
    () {
      Map<String, dynamic> lockup(String? contentId) => <String, dynamic>{
        'lockupViewModel': <String, dynamic>{
          'contentId': ?contentId,
          'metadata': <String, dynamic>{
            'lockupMetadataViewModel': <String, dynamic>{
              'title': <String, dynamic>{'content': 'Video $contentId'},
            },
          },
        },
      };

      final response = NetworkYouTubeBrowseResponse.fromJson(<String, dynamic>{
        'metadata': <String, dynamic>{
          'channelMetadataRenderer': <String, dynamic>{'externalId': 'UC_X'},
        },
        'contents': <String, dynamic>{
          'twoColumnBrowseResultsRenderer': <String, dynamic>{
            'tabs': <Map<String, dynamic>>[
              <String, dynamic>{
                'tabRenderer': <String, dynamic>{
                  'title': '视频',
                  'content': <String, dynamic>{
                    'richGridRenderer': <String, dynamic>{
                      'contents': <Map<String, dynamic>>[
                        <String, dynamic>{
                          'richItemRenderer': <String, dynamic>{
                            'content': lockup('PXC_KEEP_FIRST'),
                          },
                        },
                        <String, dynamic>{
                          'richItemRenderer': <String, dynamic>{
                            'content': lockup(null),
                          },
                        },
                        <String, dynamic>{
                          'richItemRenderer': <String, dynamic>{
                            'content': lockup('PXC_KEEP_LAST'),
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      });

      // An empty ID would leave the caller unable to open or deduplicate the
      // entry, so the entry is dropped and collection continues.
      expect(response.items.map((item) => item.contentId), [
        'PXC_KEEP_FIRST',
        'PXC_KEEP_LAST',
      ]);
    },
  );

  test('an ERROR alert is raised instead of parsing as an empty channel', () {
    // YouTube answers HTTP 200 with `alerts[].alertRenderer.type == ERROR`
    // when a channel is gone. This is the response the previous
    // `browse.json` fixture held.
    expect(
      () => NetworkYouTubeBrowseResponse.fromJson(<String, dynamic>{
        'alerts': <Map<String, dynamic>>[
          <String, dynamic>{
            'alertRenderer': <String, dynamic>{
              'type': 'ERROR',
              'text': <String, dynamic>{'simpleText': '此频道不存在。'},
            },
          },
        ],
      }),
      throwsA(isA<YpiInnerTubeException>()),
    );
  });

  test('a header lacking a channel ID does not yield an empty channel ID', () {
    // `pageHeaderRenderer` carries no channel ID, so one must come from
    // `metadata.channelMetadataRenderer.externalId`. The previous code
    // substituted an empty string, which then failed the next request against
    // the same channel.
    final withoutId = NetworkYouTubeBrowseResponse.fromJson(<String, dynamic>{
      'header': <String, dynamic>{
        'pageHeaderRenderer': <String, dynamic>{'pageTitle': 'No ID'},
      },
    });
    expect(withoutId.header, isNull);

    expect(
      () => NetworkYouTubeChannelHeader.fromJson(<String, dynamic>{
        'pageHeaderRenderer': <String, dynamic>{'pageTitle': 'No ID'},
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('parses the real watch next fixture into typed video details', () {
    final response = NetworkYouTubeWatchNextResponse.fromJson(
      loadFixtureMap('watch_next.json'),
    );
    expect(response.videoId, 'dQw4w9WgXcQ');
    expect(response.title, contains('Rick Astley'));
    expect(response.viewCountText, isNotNull);
    expect(response.publishedTimeText, isNotNull);
    expect(response.owner?.channelId, 'UCuAXFkgsw1L7xaCfnd5JJOw');
    expect(response.owner?.title, 'Rick Astley');
    expect(response.description, isNotNull);
  });

  test('parses the real watch next fixture whose body carries foreign cards', () {
    // `jNQXAC9IVRw` ("Me at the zoo") renders link-preview cards for other
    // videos inside `attributedDescription`. The parsed description must match
    // the requested video, not those cards.
    final response = NetworkYouTubeWatchNextResponse.fromJson(
      loadFixtureMap('watch_next_foreign_cards.json'),
      requestedVideoId: 'jNQXAC9IVRw',
    );
    expect(response.videoId, 'jNQXAC9IVRw');
    expect(response.description, isNot(contains('Microplastics')));
    expect(response.description, isNot(contains('Nanoplastics')));
    expect(
      response.description,
      '00:00 Intro\n00:05 The cool thing\n00:17 End',
    );
  });

  test('watch next drops link-preview cards for other videos', () {
    // Real shape of `videoId=jNQXAC9IVRw` ("Me at the zoo"): YouTube renders
    // link-preview cards for *other* videos above the video's own chapters
    // inside `attributedDescription.content`. Reading `content` verbatim put
    // the other videos' titles into this video's summary.
    const previewA =
        '\u00a0\u00a0\u00a0\u2022\u00a0Microplastics\u00a0are\u00a0accumulating\u00a0in\u00a0human\u00a0br...\u00a0\u00a0';
    const previewB =
        '\u00a0\u00a0\u00a0\u2022\u00a0\u201cNanoplastics\u00a0and\u00a0Human\u00a0Health\u201d\u00a0with\u00a0Matth...\u00a0\u00a0';
    const chapters = '00:00 Intro\n00:05 The cool thing\n00:17 End';
    const content =
        'Genuine description line\n\n'
        'Microplastics are accumulating in human brains at an alarming rate\n'
        '$previewA\n\n'
        '\u201cNanoplastics and Human Health\u201d with Matthew J Campen, PhD, MSPH\n'
        '$previewB\n\n'
        '$chapters';

    Map<String, dynamic> watch(String videoId) => <String, dynamic>{
      'onTap': <String, dynamic>{
        'innertubeCommand': <String, dynamic>{
          'watchEndpoint': <String, dynamic>{'videoId': videoId},
        },
      },
    };

    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Me at the zoo'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'owner': <String, dynamic>{
                      'videoOwnerRenderer': <String, dynamic>{
                        'navigationEndpoint': <String, dynamic>{
                          'browseEndpoint': <String, dynamic>{
                            'browseId': 'UC4QobU6STFB0P71PMvOGN5A',
                          },
                        },
                      },
                    },
                    'attributedDescription': <String, dynamic>{
                      'content': content,
                      'commandRuns': <dynamic>[
                        <String, dynamic>{
                          'startIndex': content.indexOf(previewA),
                          'length': previewA.length,
                          ...watch('0PT5c1z3LL8'),
                        },
                        <String, dynamic>{
                          'startIndex': content.indexOf(previewB),
                          'length': previewB.length,
                          ...watch('RRBN_4L09Mg'),
                        },
                        // Chapters link back to this video and must survive.
                        for (final stamp in <String>['00:00', '00:05', '00:17'])
                          <String, dynamic>{
                            'startIndex': content.indexOf(stamp),
                            'length': stamp.length,
                            ...watch('jNQXAC9IVRw'),
                          },
                      ],
                      'decorationRuns': <dynamic>[
                        for (final preview in <String>[previewA, previewB])
                          <String, dynamic>{
                            'textDecorator': <String, dynamic>{
                              'highlightTextDecorator': <String, dynamic>{
                                'startIndex': content.indexOf(preview),
                                'length': preview.length,
                              },
                            },
                          },
                      ],
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': 'jNQXAC9IVRw'},
      },
    });

    expect(response.videoId, 'jNQXAC9IVRw');
    // The video's own prose and chapters survive; only the cards go.
    expect(response.description, 'Genuine description line\n\n$chapters');
  });

  test('watch next keeps prose around an inline foreign preview', () {
    // YouTube appends a link preview inline when the description itself links
    // a video (e.g. "PSY - ‘I LUV IT’ M/V @ • PSY - ‘I LUV IT’ M/V"). Dropping
    // the whole line would erase real description text, so only the preview
    // span is removed.
    const preview =
        '\u00a0\u00a0\u00a0\u2022\u00a0PSY\u00a0-\u00a0\u2018I\u00a0LUV\u00a0IT\u2019\u00a0M/V\u00a0\u00a0';
    const prose = 'PSY - \u2018I LUV IT\u2019 M/V @';
    const content = '$prose$preview\nPSY - 8TH ALBUM on iTunes';

    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Gangnam Style'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'attributedDescription': <String, dynamic>{
                      'content': content,
                      'commandRuns': <dynamic>[
                        <String, dynamic>{
                          'startIndex': prose.length,
                          'length': preview.length,
                          'onTap': <String, dynamic>{
                            'innertubeCommand': <String, dynamic>{
                              'watchEndpoint': <String, dynamic>{
                                'videoId': 'Xvjnoagk6GU',
                              },
                            },
                          },
                        },
                      ],
                      'decorationRuns': <dynamic>[
                        <String, dynamic>{
                          'textDecorator': <String, dynamic>{
                            'highlightTextDecorator': <String, dynamic>{
                              'startIndex': prose.length,
                              'length': preview.length,
                            },
                          },
                        },
                      ],
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': '9bZkp7q19f0'},
      },
    }, requestedVideoId: '9bZkp7q19f0');

    expect(response.description, '$prose\nPSY - 8TH ALBUM on iTunes');
  });

  test('watch next keeps prose that precedes a standalone foreign preview', () {
    // A standalone preview card is `title\npreview`. When the preview instead
    // follows ordinary prose inside the same paragraph, only the preview line
    // is a card line; the prose above it must survive.
    const preview =
        '\u00a0\u00a0\u00a0\u2022\u00a0Foreign\u00a0video\u00a0title\u00a0\u00a0';
    const content = 'Genuine line one\nGenuine line two\n$preview';

    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Prose video'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'attributedDescription': <String, dynamic>{
                      'content': content,
                      'commandRuns': <dynamic>[
                        <String, dynamic>{
                          'startIndex': content.indexOf(preview),
                          'length': preview.length,
                          'onTap': <String, dynamic>{
                            'innertubeCommand': <String, dynamic>{
                              'watchEndpoint': <String, dynamic>{
                                'videoId': 'otherVideo01',
                              },
                            },
                          },
                        },
                      ],
                      'decorationRuns': <dynamic>[
                        <String, dynamic>{
                          'textDecorator': <String, dynamic>{
                            'highlightTextDecorator': <String, dynamic>{
                              'startIndex': content.indexOf(preview),
                              'length': preview.length,
                            },
                          },
                        },
                      ],
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': 'current0001'},
      },
    });

    expect(response.description, 'Genuine line one\nGenuine line two');
  });

  test('watch next keeps an ordinary foreign video link', () {
    // Only highlighted runs are injected preview cards. An authored link to
    // another video carries no highlight and must not be stripped.
    const content = 'Check out this video, it is great';

    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Link video'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'attributedDescription': <String, dynamic>{
                      'content': content,
                      'commandRuns': <dynamic>[
                        <String, dynamic>{
                          'startIndex': 0,
                          'length': 20,
                          'onTap': <String, dynamic>{
                            'innertubeCommand': <String, dynamic>{
                              'watchEndpoint': <String, dynamic>{
                                'videoId': 'otherVideo02',
                              },
                            },
                          },
                        },
                      ],
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': 'current0002'},
      },
    });

    expect(response.description, content);
  });

  test('watch next prefers the attributed body over a plain description', () {
    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Both descriptions'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'description': <String, dynamic>{
                      'simpleText': 'Plain description',
                    },
                    'attributedDescription': <String, dynamic>{
                      'content': 'Attributed body',
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': 'current0003'},
      },
    });

    expect(response.description, 'Attributed body');
  });

  test(
    'watch next does not fall back when the attributed body is filtered',
    () {
      // The attributed body exists but is entirely preview cards. Falling back
      // to the plain `description` would reintroduce the same foreign text.
      const preview =
          '\u00a0\u00a0\u00a0\u2022\u00a0Foreign\u00a0card\u00a0\u00a0';

      final response = NetworkYouTubeWatchNextResponse.fromJson(
        <String, dynamic>{
          'contents': <String, dynamic>{
            'twoColumnWatchNextResults': <String, dynamic>{
              'results': <String, dynamic>{
                'results': <String, dynamic>{
                  'contents': <dynamic>[
                    <String, dynamic>{
                      'videoPrimaryInfoRenderer': <String, dynamic>{
                        'title': <String, dynamic>{
                          'runs': <dynamic>[
                            <String, dynamic>{'text': 'Only cards'},
                          ],
                        },
                      },
                    },
                    <String, dynamic>{
                      'videoSecondaryInfoRenderer': <String, dynamic>{
                        'description': <String, dynamic>{
                          'simpleText': 'Foreign card',
                        },
                        'attributedDescription': <String, dynamic>{
                          'content': preview,
                          'commandRuns': <dynamic>[
                            <String, dynamic>{
                              'startIndex': 0,
                              'length': preview.length,
                              'onTap': <String, dynamic>{
                                'innertubeCommand': <String, dynamic>{
                                  'watchEndpoint': <String, dynamic>{
                                    'videoId': 'otherVideo04',
                                  },
                                },
                              },
                            },
                          ],
                          'decorationRuns': <dynamic>[
                            <String, dynamic>{
                              'textDecorator': <String, dynamic>{
                                'highlightTextDecorator': <String, dynamic>{
                                  'startIndex': 0,
                                  'length': preview.length,
                                },
                              },
                            },
                          ],
                        },
                      },
                    },
                  ],
                },
              },
            },
          },
          'currentVideoEndpoint': <String, dynamic>{
            'watchEndpoint': <String, dynamic>{'videoId': 'current0004'},
          },
        },
      );

      expect(response.description, isNull);
    },
  );

  test('watch next ignores unrelated renderers in the first screen', () {
    // A first screen can carry other videos' renderers beside the primary and
    // secondary ones. Only the renderers that describe this video may feed
    // its title and description.
    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'contents': <String, dynamic>{
        'twoColumnWatchNextResults': <String, dynamic>{
          'results': <String, dynamic>{
            'results': <String, dynamic>{
              'contents': <dynamic>[
                <String, dynamic>{
                  'compactVideoRenderer': <String, dynamic>{
                    'videoId': 'otherVideo03',
                    'title': <String, dynamic>{'simpleText': 'Other video'},
                  },
                },
                <String, dynamic>{
                  'videoPrimaryInfoRenderer': <String, dynamic>{
                    'title': <String, dynamic>{
                      'runs': <dynamic>[
                        <String, dynamic>{'text': 'Chosen video'},
                      ],
                    },
                  },
                },
                <String, dynamic>{
                  'videoSecondaryInfoRenderer': <String, dynamic>{
                    'attributedDescription': <String, dynamic>{
                      'content': 'Chosen body',
                    },
                  },
                },
              ],
            },
          },
        },
      },
      'currentVideoEndpoint': <String, dynamic>{
        'watchEndpoint': <String, dynamic>{'videoId': 'chosen0001'},
      },
    });

    expect(response.videoId, 'chosen0001');
    expect(response.title, 'Chosen video');
    expect(response.description, 'Chosen body');
  });

  test('watch next missing videoId throws FormatException', () {
    expect(
      () => NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
        'contents': <String, dynamic>{},
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('watch next with a usable contents list but no title throws', () {
    // 失效/受限视频的响应形态：HTTP 200、results.results.contents 非空，
    // 但里面没有 videoPrimaryInfoRenderer。兜底的 videoId 会让非空检查通过，
    // 于是返回一个标题与作者全 null 的「成功」响应。
    expect(
      () => NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
        'contents': <String, dynamic>{
          'twoColumnWatchNextResults': <String, dynamic>{
            'results': <String, dynamic>{
              'results': <String, dynamic>{
                'contents': <dynamic>[
                  <String, dynamic>{
                    'videoSecondaryInfoRenderer': <String, dynamic>{
                      'owner': <String, dynamic>{
                        'videoOwnerRenderer': <String, dynamic>{
                          'navigationEndpoint': <String, dynamic>{
                            'browseEndpoint': <String, dynamic>{
                              'browseId': 'UCuAXFkgsw1L7xaCfnd5JJOw',
                            },
                          },
                        },
                      },
                    },
                  },
                ],
              },
            },
          },
        },
      }, requestedVideoId: 'dQw4w9WgXcQ'),
      throwsA(isA<FormatException>()),
    );
  });

  test('watch next parses items from a continuation response', () {
    // 续页结构与首屏完全不同：条目在
    // onResponseReceivedActions[].appendContinuationItemsAction.continuationItems。
    // 只读首屏路径的话，续页响应会被当成「没有内容」。
    final response = NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
      'onResponseReceivedActions': <dynamic>[
        <String, dynamic>{
          'appendContinuationItemsAction': <String, dynamic>{
            'continuationItems': <dynamic>[
              <String, dynamic>{
                'videoPrimaryInfoRenderer': <String, dynamic>{
                  'title': <String, dynamic>{
                    'runs': <dynamic>[
                      <String, dynamic>{'text': 'Continued Title'},
                    ],
                  },
                  'viewCount': <String, dynamic>{
                    'videoViewCountRenderer': <String, dynamic>{
                      'viewCount': <String, dynamic>{'simpleText': '1,000次观看'},
                    },
                  },
                },
              },
              <String, dynamic>{
                'videoSecondaryInfoRenderer': <String, dynamic>{
                  'owner': <String, dynamic>{
                    'videoOwnerRenderer': <String, dynamic>{
                      'navigationEndpoint': <String, dynamic>{
                        'browseEndpoint': <String, dynamic>{
                          'browseId': 'UCuAXFkgsw1L7xaCfnd5JJOw',
                        },
                      },
                      'title': <String, dynamic>{
                        'runs': <dynamic>[
                          <String, dynamic>{'text': 'Continued Owner'},
                        ],
                      },
                    },
                  },
                  'attributedDescription': <String, dynamic>{
                    'content': 'Continued description',
                  },
                },
              },
            ],
          },
        },
      ],
    }, requestedVideoId: 'dQw4w9WgXcQ');
    expect(response.title, 'Continued Title');
    expect(response.viewCountText, '1,000次观看');
    expect(response.owner?.title, 'Continued Owner');
    expect(response.description, 'Continued description');
  });

  test('watch next reads an ERROR alert reason expressed as runs', () {
    // alert 文本有两种形态。只读 simpleText 的实现，在 runs 形态下 reason 会
    // 退化成 'InnerTube alert: ERROR'，具体原因丢掉。
    expect(
      () => NetworkYouTubeWatchNextResponse.fromJson(<String, dynamic>{
        'alerts': <dynamic>[
          <String, dynamic>{
            'alertRenderer': <String, dynamic>{
              'type': 'ERROR',
              'text': <String, dynamic>{
                'runs': <dynamic>[
                  <String, dynamic>{'text': 'Video is unavailable'},
                ],
              },
            },
          },
        ],
      }),
      throwsA(
        isA<YpiInnerTubeException>().having(
          (e) => e.reason,
          'reason',
          'Video is unavailable',
        ),
      ),
    );
  });

  test(
    'reports the errorScreen reason when the top-level reason is absent',
    () {
      // 非 OK 响应常常只有 errorScreen.playerErrorMessageRenderer.reason，
      // 顶层 playabilityStatus.reason 缺失。异常原因必须取到平台给出的
      // 文案，而不是退化成 'Player status: ...'。
      final response = <String, dynamic>{
        'playabilityStatus': <String, dynamic>{
          'status': 'LOGIN_REQUIRED',
          'errorScreen': <String, dynamic>{
            'playerErrorMessageRenderer': <String, dynamic>{
              'reason': <String, dynamic>{
                'runs': <dynamic>[
                  <String, dynamic>{'text': 'Sign in to confirm your age'},
                ],
              },
            },
          },
        },
        'videoDetails': <String, dynamic>{'videoId': 'abc123'},
      };

      expect(
        () => NetworkYouTubePlayerResponse.fromJson(response),
        throwsA(
          isA<YpiInnerTubeException>()
              .having(
                (e) => e.reason,
                'reason from errorScreen',
                'Sign in to confirm your age',
              )
              .having(
                (e) => e.reason,
                'does not fall back to bare status',
                isNot(contains('Player status:')),
              ),
        ),
      );
    },
  );

  test('reads a top-level reason expressed as a text object', () {
    // 顶层 playabilityStatus.reason 有两种形态：纯字符串与文本对象
    // （simpleText 或 runs）。只读字符串的实现在文本对象形态下，
    // reason 会退化成 'Player status: <status>'。
    final simple = <String, dynamic>{
      'playabilityStatus': <String, dynamic>{
        'status': 'LOGIN_REQUIRED',
        'reason': <String, dynamic>{
          'simpleText': 'Please sign in to confirm your age',
        },
      },
      'videoDetails': <String, dynamic>{'videoId': 'abc123'},
    };
    expect(
      () => NetworkYouTubePlayerResponse.fromJson(simple),
      throwsA(
        isA<YpiInnerTubeException>().having(
          (e) => e.reason,
          'simpleText form',
          'Please sign in to confirm your age',
        ),
      ),
    );

    final runs = <String, dynamic>{
      'playabilityStatus': <String, dynamic>{
        'status': 'LOGIN_REQUIRED',
        'reason': <String, dynamic>{
          'runs': <dynamic>[
            <String, dynamic>{'text': 'Sign in'},
            <String, dynamic>{'text': ' to continue'},
          ],
        },
      },
      'videoDetails': <String, dynamic>{'videoId': 'abc123'},
    };
    expect(
      () => NetworkYouTubePlayerResponse.fromJson(runs),
      throwsA(
        isA<YpiInnerTubeException>().having(
          (e) => e.reason,
          'runs form',
          'Sign in to continue',
        ),
      ),
    );
  });

  test('parses the real player fixture with directly playable formats', () {
    final response = NetworkYouTubePlayerResponse.fromJson(
      loadFixtureMap('player.json'),
    );

    expect(response.playabilityStatus?.status, equals('OK'));
    expect(response.videoDetails?.title, isNotEmpty);

    final streamingData = response.streamingData;
    expect(streamingData, isNotNull);
    expect(streamingData!.adaptiveFormats, isNotEmpty);
    expect(
      streamingData.adaptiveFormats.any(
        (format) => format.url != null && format.url!.isNotEmpty,
      ),
      isTrue,
      reason: 'the IOS player fixture must carry direct adaptive URLs',
    );
    expect(streamingData.hlsManifestUrl, isNotEmpty);
    expect(
      streamingData.adaptiveFormats
          .map((format) => format.height)
          .whereType<int>(),
      contains(1080),
    );
  });

  test('parses the real suggest fixture into a typed suggestion DTO', () {
    final file = File('testing/search_suggest.json');
    expect(file.existsSync(), isTrue);
    final response = NetworkYouTubeSearchSuggestions.fromResponse(
      query: 'flutter',
      responseBody: file.readAsStringSync(),
    );
    expect(response.query, 'flutter');
    expect(response.suggestions, isNotEmpty);
  });

  test('strips non-printable control characters from search suggestions', () {
    const rawResponseBody = '''
window.google.ac.h(["test", [
  ["flutter\\u0000tutorial\\r\\n", 0],
  ["\\u001fbad\\u007f string", 0],
  ["\\u0000\\u001f", 0],
  ["clean query", 0]
]])
''';
    final response = NetworkYouTubeSearchSuggestions.fromResponse(
      query: 'test',
      responseBody: rawResponseBody,
    );
    expect(response.suggestions, [
      'fluttertutorial',
      'bad string',
      'clean query',
    ]);
  });

  test('parses the real comments fixture into typed comment threads', () {
    final response = NetworkYouTubeCommentsResponse.fromJson(
      loadFixtureMap('comments.json'),
    );
    expect(response.headerCountText, isNotNull);
    expect(response.headerCountText, isNotEmpty);
    expect(response.items, isNotEmpty);

    final first = response.items.first;
    expect(first.commentId, isNotEmpty);
    expect(first.text, isNotNull);
    expect(first.text, isNotEmpty);
    expect(first.author?.displayName, isNotNull);
    expect(first.author?.channelId, isNotNull);
    expect(first.author?.avatar?.thumbnails, isNotEmpty);
    expect(first.publishedTimeText, isNotNull);
    expect(first.likeCountText, isNotNull);

    expect(response.continuationToken, isNotNull);
    expect(response.continuationToken, isNotEmpty);
  });

  test('parses legacy commentRenderer structure in commentThreadRenderer', () {
    final response = NetworkYouTubeCommentsResponse.fromJson({
      'onResponseReceivedEndpoints': [
        {
          'reloadContinuationItemsCommand': {
            'continuationItems': [
              {
                'commentsHeaderRenderer': {
                  'countText': {'simpleText': '100'},
                },
              },
              {
                'commentThreadRenderer': {
                  'comment': {
                    'commentRenderer': {
                      'commentId': 'LEGACY_COMMENT_1',
                      'authorText': {'simpleText': 'Legacy Author'},
                      'authorEndpoint': {
                        'browseEndpoint': {'browseId': 'UC_LEGACY_1'},
                      },
                      'authorThumbnail': {
                        'thumbnails': [
                          {'url': 'https://yt.com/avatar.jpg'},
                        ],
                      },
                      'contentText': {'simpleText': 'Legacy Comment Text'},
                      'publishedTimeText': {'simpleText': '2 hours ago'},
                      'voteCount': {'simpleText': '42'},
                      'replyCount': 5,
                    },
                  },
                },
              },
            ],
          },
        },
      ],
    });

    expect(response.headerCountText, '100');
    expect(response.items, hasLength(1));
    final comment = response.items.single;
    expect(comment.commentId, 'LEGACY_COMMENT_1');
    expect(comment.author?.displayName, 'Legacy Author');
    expect(comment.author?.channelId, 'UC_LEGACY_1');
    expect(
      comment.author?.avatar?.thumbnails.first.url,
      'https://yt.com/avatar.jpg',
    );
    expect(comment.text, 'Legacy Comment Text');
    expect(comment.publishedTimeText, '2 hours ago');
    expect(comment.likeCountText, '42');
    expect(comment.replyCount, 5);
  });
  test('rejects a comments response with no continuation endpoints', () {
    // 响应结构变化时端点会整个消失。静默返回空列表会让调用方把
    // 「解析器不认识这个响应」误当成「视频没有评论」。
    expect(
      () => NetworkYouTubeCommentsResponse.fromJson(<String, dynamic>{
        'responseContext': <String, dynamic>{},
        'onResponseReceivedEndpoints': <dynamic>[],
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'takes the comments continuation token only from the comments section',
    () {
      // 非评论区段排在前面且同样带 continuationItemRenderer。旧条件
      // `targetId == 'comments-section' || commentsContinuationToken == null`
      // 会让前者的令牌抢先写入，而 `??=` 使评论区令牌无法覆盖它。
      Map<String, dynamic> section(String key, String name, String token) =>
          <String, dynamic>{
            'itemSectionRenderer': <String, dynamic>{
              key: name,
              'contents': <dynamic>[
                <String, dynamic>{
                  'continuationItemRenderer': <String, dynamic>{
                    'continuationEndpoint': <String, dynamic>{
                      'continuationCommand': <String, dynamic>{'token': token},
                    },
                  },
                },
              ],
            },
          };

      final json = <String, dynamic>{
        'currentVideoEndpoint': <String, dynamic>{
          'watchEndpoint': <String, dynamic>{'videoId': 'VIDEO_ID'},
        },
        'contents': <String, dynamic>{
          'twoColumnWatchNextResults': <String, dynamic>{
            'results': <String, dynamic>{
              'results': <String, dynamic>{
                'contents': <dynamic>[
                  <String, dynamic>{
                    'videoPrimaryInfoRenderer': <String, dynamic>{
                      'title': <String, dynamic>{
                        'runs': <dynamic>[
                          <String, dynamic>{'text': 'A title'},
                        ],
                      },
                    },
                  },
                  section(
                    'sectionId',
                    'related-items-section',
                    'RELATED_SECTION_TOKEN',
                  ),
                  section(
                    'targetId',
                    'comments-section',
                    'COMMENTS_SECTION_TOKEN',
                  ),
                ],
              },
            },
          },
        },
      };

      final response = NetworkYouTubeWatchNextResponse.fromJson(json);

      expect(response.commentsContinuationToken, 'COMMENTS_SECTION_TOKEN');
    },
  );
}
