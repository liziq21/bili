import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';

/// 仓库操作失败时压在页面顶部的一条提示。
class const LibraryOperationError({super.key, required final String message})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      content: Text(message),
      leading: Icon(AppIcons.error, color: Theme.of(context).colorScheme.error),
      actions: const [SizedBox.shrink()],
    );
  }
}
