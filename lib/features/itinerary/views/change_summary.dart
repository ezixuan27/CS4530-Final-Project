import 'package:flutter/material.dart';

import '../../../models/change_request.dart';
import '../view_models/itinerary_view_model.dart';

/// One "Field: old → new" line per field a request changes.
/// Shared by Suggest Change history and Review Suggestions.
class ChangeSummary extends StatelessWidget {
  const ChangeSummary({super.key, required this.request});

  final ChangeRequest request;

  static String _time(DateTime t) =>
      '${ItineraryViewModel.formatDay(t)}, ${ItineraryViewModel.formatTime(t)}';

  @override
  Widget build(BuildContext context) {
    final r = request;
    final rows = <(String, String, String)>[
      for (final field in r.changedFields)
        switch (field) {
          ItineraryField.title => ('Title', r.originalTitle, r.proposedTitle!),
          ItineraryField.time => (
            'Time',
            _time(r.originalTime),
            _time(r.proposedTime!),
          ),
          ItineraryField.meetingPoint => (
            'Meeting point',
            r.originalMeetingPoint,
            r.proposedMeetingPoint!,
          ),
          ItineraryField.category => (
            'Category',
            r.originalCategory.label,
            r.proposedCategory!.label,
          ),
        },
    ];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, from, to) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: from,
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                  const TextSpan(text: '  →  '),
                  TextSpan(text: to),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A suggestion's note, labeled like the change rows.
class NoteText extends StatelessWidget {
  const NoteText(this.note, {super.key});

  final String note;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(
          text: 'Note: ',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        TextSpan(text: note),
      ],
    ),
  );
}

/// A small Pending / Approved / Declined label.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final ChangeStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      ChangeStatus.pending => ('Pending', Colors.orange),
      ChangeStatus.approved => ('Approved', Colors.green),
      ChangeStatus.declined => ('Declined', Colors.red),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
