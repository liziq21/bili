import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// 字号只能来自 `$styles.text`（R6）。
///
/// 逐处 `copyWith(fontSize: N)` 的 N 不乘 `AppStyle.scale`：平板（scale
/// 1.1/1.2）上语义层级整体放大，这些字面量原地不动，同一屏出现「标题放大、
/// 标签没放大」（#973）。密集行改用 `labelDense` / `bodyDense` 等 token，
/// 由本测试守住不再退回字面量。
///
/// 判据走 AST 而不是行内正则：`fontSize: compact ? 12 : 13` 与跨行的
/// `fontSize:\n  12` 都不是「冒号后紧跟数字」，正则放过它们，门禁就成了纸面
/// 约定。这里收集 `fontSize:` 具名参数里**纯字面量**的表达式（数字、括号、
/// 三元、字面量运算），由 token 派生的写法（如
/// `(_style.fontSize ?? 14) * 1.1`、弹幕用户字号 `fontSize: value`）不受影响。
///
/// 豁免按精确相对路径，不按文件名：否则将来任何目录下新增一个 `app.dart`
/// 都会静默免检。
const _allowedPaths = {'lib/app.dart', 'lib/design/app_style.dart'};

void main() {
  test(
    'flags literal font sizes, including conditional and multiline forms',
    () {
      expect(
        findFontSizeLiterals('var s = TextStyle(fontSize: 12);'),
        hasLength(1),
      );
      expect(
        findFontSizeLiterals('var s = TextStyle(fontSize: flag ? 12 : 13);'),
        hasLength(1),
      );
      expect(
        findFontSizeLiterals('var s = TextStyle(\n  fontSize:\n    12,\n);'),
        hasLength(1),
      );
      expect(
        findFontSizeLiterals('var s = TextStyle(fontSize: 12 + 1);'),
        hasLength(1),
      );
      expect(
        findFontSizeLiterals('var s = TextStyle(fontSize: size);'),
        isEmpty,
      );
      expect(
        findFontSizeLiterals(
          'var s = TextStyle(fontSize: (s.fontSize ?? 14) * 1.1);',
        ),
        isEmpty,
      );
    },
  );

  test('app/lib contains no literal font sizes', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (_allowedPaths.contains(entity.path.replaceAll(r'\', '/'))) {
        continue;
      }

      final source = entity.readAsStringSync();
      for (final hit in findFontSizeLiterals(source)) {
        final line =
            '\n'.allMatches(source.substring(0, hit.offset)).length + 1;
        offenders.add('${entity.path}:$line: ${hit.expression}');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Font sizes must come from \$styles.text tokens. Add a token in '
          'app_style.dart instead of overriding fontSize.',
    );
  });
}

/// `fontSize:` 具名参数里的纯字面量表达式。
List<({int offset, String expression})> findFontSizeLiterals(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final visitor = _FontSizeVisitor();
  unit.accept(visitor);
  return visitor.hits;
}

bool _isLiteralOnly(Expression expression) => switch (expression) {
  IntegerLiteral() || DoubleLiteral() => true,
  ParenthesizedExpression(:final expression) => _isLiteralOnly(expression),
  PrefixExpression(:final operand) => _isLiteralOnly(operand),
  ConditionalExpression(:final thenExpression, :final elseExpression) =>
    _isLiteralOnly(thenExpression) && _isLiteralOnly(elseExpression),
  BinaryExpression(:final leftOperand, :final rightOperand) =>
    _isLiteralOnly(leftOperand) && _isLiteralOnly(rightOperand),
  _ => false,
};

class _FontSizeVisitor() extends RecursiveAstVisitor<void> {
  final hits = <({int offset, String expression})>[];

  @override
  void visitNamedArgument(NamedArgument node) {
    if (node.name.lexeme == 'fontSize' &&
        _isLiteralOnly(node.argumentExpression)) {
      hits.add((
        offset: node.offset,
        expression: node.argumentExpression.toSource(),
      ));
    }
    super.visitNamedArgument(node);
  }
}
