import 'package:flutter/material.dart';
import '../widgets/aa_animated_tbt_widget.dart';

/// Pestaña **A. AUTO**: vista dedicada de navegación **Turn-by-Turn** animada
/// alimentada por `NAVIGATION_UPDATE` de Open Headunit.
class AndroidAutoHubScreen extends StatelessWidget {
  const AndroidAutoHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AaAnimatedTurnByTurnView(
      compact: false,
      showOpenHeadunitButton: true,
    );
  }
}
