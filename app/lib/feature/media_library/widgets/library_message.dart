import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../../../ui/common/empty_state.dart';
import '../../../ui/common/scroll_safe_center.dart';

class const LibraryMessage({
  super.key,
  required final IconData icon,
  required final String message,
  final ({String label, VoidCallback onPressed})? action,
  final bool loading = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return ScrollSafeCenter(
      padding: EdgeInsets.symmetric(horizontal: $styles.insets.md),
      child: EmptyState(
        icon: icon,
        iconSize: 44,
        message: message,
        loading: loading,
        action: action == null
            ? null
            : TextButton(
                onPressed: action.onPressed,
                child: Text(action.label),
              ),
      ),
    );
  }
}
