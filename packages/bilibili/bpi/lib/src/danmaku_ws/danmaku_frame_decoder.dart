import '../utils/bounded_zlib.dart';
import 'danmaku_message.dart';
import 'packet.dart';

/// Bounded decoder for the live danmaku frame stream.
///
/// The stream can contain zlib-compressed packets whose bodies hold more
/// packets, so both the buffered byte count and the compression nesting depth
/// are capped. Input beyond either cap is dropped instead of allocated, which
/// keeps a crafted frame from exhausting memory or the call stack.
///
/// Those two caps apply per buffer and per branch, so a frame that fans out
/// into many compressed siblings could still multiply them. Every [add] call
/// therefore also has a cumulative decompression budget and a message cap;
/// crossing either one drops the rest of that frame.
class DanmakuFrameDecoder({
  final int maxBuffer = 64 * 1024,
  final int maxDepth = 3,
  final int maxDecompressedBytes = 256 * 1024,
  final int maxMessages = 2000,
}) {
  List<int> _buffer = [];
  int _remainingBytes = 0;
  bool _exhausted = false;

  /// Feeds [data] into the decoder and returns the messages it completes.
  List<DanmakuMessage> add(List<int> data) {
    final messages = <DanmakuMessage>[];
    _remainingBytes = maxDecompressedBytes;
    _exhausted = false;
    if (data.length > maxBuffer || _buffer.length + data.length > maxBuffer) {
      _buffer = [];
      return messages;
    }
    _buffer.addAll(data);
    final rest = _drain(_buffer, 0, messages);
    _buffer = _exhausted ? <int>[] : rest;
    return messages;
  }

  /// Drops any partially buffered frame.
  void reset() => _buffer = [];

  /// Parses complete packets from [buffer] and returns the unconsumed bytes.
  ///
  /// Only the top-level input keeps a remainder across calls. A decompressed
  /// body is parsed from its own local buffer, so sibling packets from the
  /// outer stream never inherit the compressed packet's depth.
  List<int> _drain(List<int> buffer, int depth, List<DanmakuMessage> messages) {
    while (!_exhausted) {
      if (buffer.length < 16) return buffer;
      final packetLen = _readU32(buffer, 0);
      // A bad length would otherwise pin every later frame behind it.
      if (packetLen < 16 || packetLen > maxBuffer) return [];
      if (packetLen > buffer.length) return buffer;
      final (packet, rest) = WsPacket.split(buffer);
      buffer = rest;
      _handlePacket(packet, depth, messages);
    }
    return const [];
  }

  void _handlePacket(
    WsPacket packet,
    int depth,
    List<DanmakuMessage> messages,
  ) {
    if (packet.protocolVersion == 2) {
      if (depth >= maxDepth) return;
      final decompressed = _decompress(packet.body);
      if (decompressed.isNotEmpty) {
        _drain(decompressed, depth + 1, messages);
      }
      return;
    }
    if (packet.operation != WsOperation.message.code) return;
    if (messages.length >= maxMessages) {
      _exhausted = true;
      return;
    }
    final message = DanmakuMessage.parse(packet.body);
    if (message != null) messages.add(message);
  }

  /// Decompresses [body] while charging the output to this call's budget.
  ///
  /// The attempt is charged in full even when it fails: an aborting decode has
  /// already produced output, and the abort path cannot report how much. Once
  /// the budget no longer covers a full per-packet decode, the frame ends
  /// instead of paying for more attempts.
  List<int> _decompress(List<int> body) {
    final allowance = _remainingBytes < maxBuffer ? _remainingBytes : maxBuffer;
    if (allowance <= 0) {
      _exhausted = true;
      return const [];
    }
    try {
      final decoded = BoundedZlib.decode(body, maxBytes: allowance);
      _remainingBytes -= decoded.length;
      return decoded;
    } on Object {
      _remainingBytes -= allowance;
      // A short allowance means the frame budget, not the per-packet cap, is
      // what the payload ran into.
      if (allowance < maxBuffer) _exhausted = true;
      return const [];
    }
  }

  int _readU32(List<int> bytes, int offset) =>
      ((bytes[offset] & 0xFF) << 24) |
      ((bytes[offset + 1] & 0xFF) << 16) |
      ((bytes[offset + 2] & 0xFF) << 8) |
      (bytes[offset + 3] & 0xFF);
}
