import 'package:flutter/material.dart';

import '../../../widgets/placeholder_screen.dart';

/// Route argument for Suggest Change: which item in which trip.
class SuggestChangeArgs {
  final String tripId;
  final String itemId;

  const SuggestChangeArgs({required this.tripId, required this.itemId});
}

class SuggestChangeScreen extends StatelessWidget {
  const SuggestChangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PlaceholderScreen(
      title: 'Suggest Change',
      story: 'Story 4 · Suggest a change',
      owner: 'Member B',
      actions: [],
    );
  }
}
