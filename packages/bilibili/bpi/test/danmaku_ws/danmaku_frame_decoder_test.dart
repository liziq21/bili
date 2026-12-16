import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:bpi/src/danmaku_ws/danmaku_frame_decoder.dart';
import 'package:bpi/src/danmaku_ws/packet.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

List<int> _messageFrame(String text) {
  final body = utf8.encode(
    jsonEncode({
      'cmd': 'DANMU_MSG',
      'info': [
        [0, 1, 25, 16777215, 0, 0, 'h', 1],
        text,
      ],
    }),
  );
  return WsPacket(
    packetLen: 16 + body.length,
    headerLen: 16,
    protocolVersion: 0,
    operation: WsOperation.message.code,
    sequence: 1,
    body: body,
  ).encode();
}

List<int> _messageFrames(String prefix, int count) => [
  for (var i = 0; i < count; i++) ..._messageFrame('$prefix$i'),
];

List<int> _zlibFrame(List<int> payload) {
  final compressed = ZLibCodec().encode(payload);
  return WsPacket(
    packetLen: 16 + compressed.length,
    headerLen: 16,
    protocolVersion: 2,
    operation: WsOperation.message.code,
    sequence: 1,
    body: compressed,
  ).encode();
}

void main() {
  group('DanmakuFrameDecoder', () {
    test('parses a plain message frame', () {
      final messages = DanmakuFrameDecoder().add(_messageFrame('plain'));
      expect(messages, hasLength(1));
      expect(messages.single.content, 'plain');
    });

    test('parses a zlib-compressed message frame', () {
      final messages = DanmakuFrameDecoder().add(
        _zlibFrame(_messageFrame('compressed')),
      );
      expect(messages, hasLength(1));
      expect(messages.single.content, 'compressed');
    });

    test('parses sibling compressed frames in one chunk', () {
      final chunk = [
        ..._zlibFrame(_messageFrame('first')),
        ..._zlibFrame(_messageFrame('second')),
        ..._zlibFrame(_messageFrame('third')),
        ..._zlibFrame(_messageFrame('fourth')),
      ];
      final messages = DanmakuFrameDecoder().add(chunk);
      expect(messages.map((message) => message.content), [
        'first',
        'second',
        'third',
        'fourth',
      ]);
    });

    test(
      'drops a malformed packet length instead of blocking later frames',
      () {
        final decoder = DanmakuFrameDecoder();
        final malformed = List<int>.filled(16, 0);
        expect(decoder.add([...malformed, ..._messageFrame('lost')]), isEmpty);
        expect(
          decoder.add(_messageFrame('after reset')).single.content,
          'after reset',
        );
      },
    );

    test('rejects an oversized chunk without reading its elements', () {
      final messages = DanmakuFrameDecoder().add(_OversizedProbe());
      expect(messages, isEmpty);
    });

    test('buffers a frame split across two chunks', () {
      final decoder = DanmakuFrameDecoder();
      final frame = _messageFrame('split across chunks');
      final cut = frame.length ~/ 2;
      expect(decoder.add(frame.sublist(0, cut)), isEmpty);
      final messages = decoder.add(frame.sublist(cut));
      expect(messages, hasLength(1));
      expect(messages.single.content, 'split across chunks');
    });

    test('allows nesting up to the depth limit', () {
      var frame = _messageFrame('three levels');
      for (var i = 0; i < 3; i++) {
        frame = _zlibFrame(frame);
      }
      final messages = DanmakuFrameDecoder().add(frame);
      expect(messages, hasLength(1));
      expect(messages.single.content, 'three levels');
    });

    test('drops a frame nested deeper than the limit without throwing', () {
      var frame = _messageFrame('too deep');
      for (var i = 0; i < 5; i++) {
        frame = _zlibFrame(frame);
      }
      final decoder = DanmakuFrameDecoder();
      expect(decoder.add(frame), isEmpty);
      expect(
        decoder.add(_zlibFrame(_messageFrame('after'))).single.content,
        'after',
      );
    });

    test('drops a decompression bomb instead of materialising it', () {
      final bomb = _zlibFrame(List.filled(256 * 1024, 0x20));
      final decoder = DanmakuFrameDecoder();
      expect(decoder.add(bomb), isEmpty);
      expect(
        decoder.add(_zlibFrame(_messageFrame('after bomb'))).single.content,
        'after bomb',
      );
    });

    test('drops an oversized raw chunk before buffering it', () {
      final decoder = DanmakuFrameDecoder(maxBuffer: 512);
      expect(decoder.add(List.filled(1024, 0)), isEmpty);
      expect(decoder.add(_messageFrame('after')).single.content, 'after');
    });

    test('parses every message of a nested frame inside the budget', () {
      var frame = _messageFrames('nested', 20);
      for (var i = 0; i < 3; i++) {
        frame = _zlibFrame(frame);
      }
      final messages = DanmakuFrameDecoder().add(frame);
      expect(messages.map((message) => message.content), [
        for (var i = 0; i < 20; i++) 'nested$i',
      ]);
    });

    test('stops a single frame at the message cap', () {
      final decoder = DanmakuFrameDecoder(maxMessages: 5);
      final messages = decoder.add(_messageFrames('capped', 12));
      expect(messages.map((message) => message.content), [
        'capped0',
        'capped1',
        'capped2',
        'capped3',
        'capped4',
      ]);
      expect(decoder.add(_messageFrame('after')).single.content, 'after');
    });

    test('drops siblings past the decompression budget for one frame', () {
      final inner = _messageFrames('budget', 10);
      final sibling = _zlibFrame(inner);
      final outerPayload = [...sibling, ...sibling, ...sibling, ...sibling];
      final frame = _zlibFrame(outerPayload);
      // The outer payload is charged first, so this budget admits exactly one
      // sibling and rejects the second.
      final decoder = DanmakuFrameDecoder(
        maxDecompressedBytes: outerPayload.length + inner.length + 1,
      );
      final messages = decoder.add(frame);
      expect(messages.map((message) => message.content), [
        for (var i = 0; i < 10; i++) 'budget$i',
      ]);
      expect(decoder.add(_messageFrame('after')).single.content, 'after');
    });

    test('drops a corrupt compressed payload and keeps its siblings', () {
      final corrupt = WsPacket(
        packetLen: 16 + 8,
        headerLen: 16,
        protocolVersion: 2,
        operation: WsOperation.message.code,
        sequence: 1,
        body: List.filled(8, 0xFF),
      ).encode();
      final frame = _zlibFrame([
        ...corrupt,
        ..._zlibFrame(_messageFrame('survivor')),
      ]);
      final messages = DanmakuFrameDecoder().add(frame);
      expect(messages.single.content, 'survivor');
    });

    test('charges a failed decompression against the frame budget', () {
      // The payload overflows the per-packet cap, so it yields no messages,
      // but decoding it still costs work and must spend the frame's budget.
      // Both packets go in unwrapped: the first attempt gets the full
      // per-packet allowance, so only charging the failure can stop the
      // sibling behind it.
      final bomb = _zlibFrame(List.filled(80 * 1024, 0x20));
      final decoder = DanmakuFrameDecoder(maxDecompressedBytes: 64 * 1024);
      expect(
        decoder.add([...bomb, ..._zlibFrame(_messageFrame('after bomb'))]),
        isEmpty,
      );
      expect(decoder.add(_messageFrame('after')).single.content, 'after');
    });

    test('parses a heavy but plausible burst frame', () {
      // A busy room batches roughly a second of chat into one frame: a few
      // hundred messages, still far below both caps.
      final frame = _zlibFrame(_messageFrames('burst', 300));
      expect(frame.length, lessThan(8 * 1024));
      expect(DanmakuFrameDecoder().add(frame), hasLength(300));
    });

    test('warns once when a cap cuts a frame short', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      final decoder = DanmakuFrameDecoder(maxMessages: 2);
      final frame = _zlibFrame(_messageFrames('cap', 5));

      expect(decoder.add(frame), hasLength(2));
      expect(decoder.add(frame), hasLength(2));

      expect(records, hasLength(1));
      expect(records.single.level, Level.WARNING);
      expect(records.single.loggerName, 'DanmakuFrameDecoder');
    });

    test('stays quiet when every frame fits', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);

      DanmakuFrameDecoder().add(_zlibFrame(_messageFrame('quiet')));

      expect(records, isEmpty);
    });

    test('warns when a packet outgrows the per-packet cap', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      // 80 KiB of filler beats the 64 KiB per-packet allowance while the
      // 256 KiB frame budget still has room.
      final compressed = ZLibCodec().encode(List.filled(80 * 1024, 0x20));
      final oversized = WsPacket(
        packetLen: 16 + compressed.length,
        headerLen: 16,
        protocolVersion: 2,
        operation: WsOperation.message.code,
        sequence: 1,
        body: compressed,
      ).encode();
      final decoder = DanmakuFrameDecoder();

      expect(decoder.add(oversized), isEmpty);
      expect(records, hasLength(1));
      expect(records.single.level, Level.WARNING);
      // Only that packet was dropped, so the next frame still parses.
      expect(
        decoder.add(_zlibFrame(_messageFrame('after'))).single.content,
        'after',
      );
    });

    test('warns when a frame nests deeper than the limit', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      var frame = _messageFrame('too deep');
      for (var i = 0; i < 5; i++) {
        frame = _zlibFrame(frame);
      }

      DanmakuFrameDecoder().add(frame);

      expect(records, hasLength(1));
      expect(records.single.level, Level.WARNING);
    });

    test('warns when a packet length exceeds the buffer cap', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      // A 16-byte header that declares 64 KiB + 1, more than the buffer allows.
      final lying = <int>[0, 1, 0, 1, 0, 16, 0, 0, 0, 0, 0, 5, 0, 0, 0, 1];

      expect(DanmakuFrameDecoder().add(lying), isEmpty);
      expect(records, hasLength(1));
      expect(records.single.level, Level.WARNING);
    });

    test('warns when a chunk exceeds the buffer cap', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);

      expect(DanmakuFrameDecoder().add(List.filled(64 * 1024 + 1, 0)), isEmpty);
      expect(records, hasLength(1));
      expect(records.single.level, Level.WARNING);
    });

    test('stays quiet for a corrupt payload while the budget is intact', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      final corrupt = WsPacket(
        packetLen: 16 + 8,
        headerLen: 16,
        protocolVersion: 2,
        operation: WsOperation.message.code,
        sequence: 1,
        body: List.filled(8, 0xFF),
      ).encode();

      DanmakuFrameDecoder().add(corrupt);

      expect(records, isEmpty);
    });

    test('drops a frame whose compressed siblings fan out past the budget', () {
      final sibling = _zlibFrame(_messageFrames('fan', 100));
      final frame = _zlibFrame([for (var i = 0; i < 40; i++) ...sibling]);
      // A small frame that would otherwise parse 4,000 messages.
      expect(frame.length, lessThan(16 * 1024));
      final decoder = DanmakuFrameDecoder();
      final messages = decoder.add(frame);
      expect(messages, hasLength(2000));
      expect(decoder.add(_messageFrame('after')).single.content, 'after');
    });
  });
}

class _OversizedProbe extends ListBase<int> {
  @override
  int get length => 64 * 1024 + 1;

  @override
  set length(int value) => throw StateError('length must not be set');

  @override
  int operator [](int index) => throw StateError('elements must not be read');

  @override
  void operator []=(int index, int value) =>
      throw StateError('elements must not be written');
}
