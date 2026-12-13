import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../main.dart';

/// 命名输入对话框的共同骨架。
///
/// 只负责文本输入、空值校验与取消/确认动作；调用点决定标题、标签、长度、
/// 空值语义、额外字段与提交结果。带来源选择等额外字段的对话框通过
/// [leading] 注入，避免把业务字段塞进共享组件。
class const NameInputDialog({
  super.key,
  required final String title,
  required final String label,
  required final int maxLength,
  required final String confirmLabel,
  required final String cancelLabel,
  final String initialValue = '',
  final String? hintText,
  final String? requiredMessage,
  final bool allowEmpty = false,
  final bool submitHaptic = false,
  final Widget? leading,
  final void Function(String name)? onConfirm,
}) extends StatefulWidget {
  @override
  State<NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState() extends State<NameInputDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String name) {
    final onConfirm = widget.onConfirm;
    if (onConfirm != null) {
      onConfirm(name);
      return;
    }
    Navigator.of(context).pop(name);
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      final requiredMessage = widget.requiredMessage;
      if (requiredMessage != null) {
        setState(() => _error = requiredMessage);
      }
      if (!widget.allowEmpty) return;
      _finish('');
      return;
    }
    _finish(name);
  }

  void _submitWithHaptic() {
    if (widget.submitHaptic) HapticFeedback.lightImpact();
    _submit();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.leading case final leading?) ...[
            leading,
            SizedBox(height: $styles.insets.sm),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: widget.maxLength,
            decoration: InputDecoration(
              labelText: widget.label,
              hintText: _error == null ? widget.hintText : null,
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submitWithHaptic(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        if (widget.requiredMessage != null)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) => FilledButton(
              onPressed: value.text.trim().isEmpty ? null : _submitWithHaptic,
              child: Text(widget.confirmLabel),
            ),
          )
        else
          FilledButton(
            onPressed: _submitWithHaptic,
            child: Text(widget.confirmLabel),
          ),
      ],
    );
  }
}
