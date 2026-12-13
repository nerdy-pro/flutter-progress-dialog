import 'package:material_ui/material_ui.dart';

/// A Material-styled dialog that displays a centered [CircularProgressIndicator].
///
/// Used as the default UI for [showProgressDialog] and [showAdaptiveProgressDialog]
/// on non-Apple platforms.
class ProgressBarDialog extends StatelessWidget {
  const ProgressBarDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return const Dialog(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: SizedBox(
          height: 40,
          width: 40,
          child: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );
  }
}
