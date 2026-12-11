import 'package:material_ui/material_ui.dart';

import '../../main.dart';

/// A titled page that swaps a scrollable list for a centered spinner while
/// [loading].
///
/// Settings subpages across several Features render the same
/// `Scaffold`/`AppBar`/loading/`ListView` skeleton. This keeps that skeleton in
/// one place; it only receives display inputs and does not read business state.
class const LoadingListScaffold({
  required final String title,
  required final bool loading,
  required final List<Widget> children,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: EdgeInsets.symmetric(vertical: $styles.insets.xs),
            children: children,
          ),
  );
}
