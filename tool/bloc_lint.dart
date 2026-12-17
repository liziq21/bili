// 官方 BLoC 专项 lint 的入口。
//
// bloc_lint 只提供 Linter API，可执行文件来自预发布包 bloc_tools，所以这里
// 直接调用官方 Linter，不额外引入工具链。规则、严重级别与排除项仍由
// analysis_options.yaml 的 `bloc:` 段决定，`// ignore:` 也照常生效。
//
// 用法：dart run tool/bloc_lint.dart [path ...]
// 默认检查 app/lib 与 packages；发现诊断时以 1 退出。

import 'dart:io';

import 'package:bloc_lint/bloc_lint.dart';
import 'package:path/path.dart' as p;

void main(List<String> arguments) {
  final targets = arguments.isEmpty ? const ['app/lib', 'packages'] : arguments;
  const linter = Linter();
  var issueCount = 0;

  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('bloc_lint: $target does not exist');
      exitCode = 2;
      return;
    }

    final uri = type == FileSystemEntityType.directory
        ? Directory(target).absolute.uri
        : File(target).absolute.uri;
    final results = linter.analyze(uri: uri);
    final paths = results.keys.toList()..sort();

    for (final path in paths) {
      final diagnostics = results[path]!
        ..sort((a, b) {
          final line = a.range.start.line.compareTo(b.range.start.line);
          return line != 0
              ? line
              : a.range.start.character.compareTo(b.range.start.character);
        });
      for (final diagnostic in diagnostics) {
        issueCount++;
        final line = diagnostic.range.start.line + 1;
        final column = diagnostic.range.start.character + 1;
        stdout.writeln(
          '${p.relative(path)}:$line:$column: '
          '${diagnostic.severity.name} ${diagnostic.code}: '
          '${diagnostic.message}',
        );
      }
    }
  }

  if (issueCount > 0) {
    stderr.writeln('bloc_lint: $issueCount issue(s) found');
    exitCode = 1;
    return;
  }
  stdout.writeln('bloc_lint: no issues found');
}
