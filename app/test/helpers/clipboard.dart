import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 拦截 `Clipboard.setData` 并记录调用。
///
/// [gate] 未完成前写入保持挂起，用于断言「写入落地前不提示成功」；
/// [error] 非空时写入以该错误失败，用于断言失败提示。
List<MethodCall> mockClipboardWrites({Completer<void>? gate, Object? error}) {
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method != 'Clipboard.setData') return null;
    calls.add(call);
    if (gate != null) await gate.future;
    if (error != null) throw error;
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}
