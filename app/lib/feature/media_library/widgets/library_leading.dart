import 'package:material_ui/material_ui.dart';

import '../../../main.dart';

class const LibraryLeading({super.key, required final IconData icon})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(icon, color: $styles.colors.onSurfaceVariant),
    );
  }
}
