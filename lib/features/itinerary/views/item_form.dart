import 'package:flutter/material.dart';

import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import '../view_models/itinerary_view_model.dart';
import 'category_style.dart';

/// Title, date, time, meeting point, and category fields for an item.
/// Shared by the organizer's add/edit page and Suggest Change.
class ItemFormFields extends StatelessWidget {
  const ItemFormFields({
    super.key,
    required this.title,
    required this.meetingPoint,
    required this.time,
    required this.onTimeChanged,
    required this.category,
    required this.onCategoryChanged,
    required this.firstDate,
    required this.lastDate,
    this.original,
  });

  /// If set, fields that differ from it are highlighted with the old value.
  final ItineraryItem? original;
  final TextEditingController title;
  final TextEditingController meetingPoint;
  final DateTime time;
  final ValueChanged<DateTime> onTimeChanged;
  final ItineraryCategory category;
  final ValueChanged<ItineraryCategory> onCategoryChanged;
  final DateTime firstDate;
  final DateTime lastDate;

  Future<void> _pickDate(BuildContext context) async {
    final day = DateUtils.dateOnly(time);
    final picked = await showDatePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDate: day.isBefore(firstDate)
          ? firstDate
          : (day.isAfter(lastDate) ? lastDate : day),
    );
    if (picked != null) {
      onTimeChanged(
        DateTime(picked.year, picked.month, picked.day, time.hour, time.minute),
      );
    }
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time),
    );
    if (picked != null) {
      onTimeChanged(
        DateTime(time.year, time.month, time.day, picked.hour, picked.minute),
      );
    }
  }

  InputDecoration _decoration(BuildContext context, String label, String? was) {
    if (was == null) return InputDecoration(labelText: label);
    final color = Theme.of(context).colorScheme.primary;
    return InputDecoration(
      labelText: label,
      helperText: 'Was: $was',
      helperStyle: TextStyle(color: color),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: color, width: 2),
      ),
    );
  }

  Widget _was(BuildContext context, String was) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      'Was: $was',
      style: TextStyle(color: Theme.of(context).colorScheme.primary),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final o = original;
    final titleWas = o != null && title.text.trim() != o.title ? o.title : null;
    final placeWas = o != null && meetingPoint.text.trim() != o.meetingPoint
        ? o.meetingPoint
        : null;
    final timeChanged = o != null && time != o.time;
    final categoryChanged = o != null && category != o.category;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: title,
          decoration: _decoration(context, 'Title', titleWas),
          textCapitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(context),
                icon: const Icon(Icons.calendar_today),
                label: Text(ItineraryViewModel.formatDay(time)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickTime(context),
                icon: const Icon(Icons.schedule),
                label: Text(ItineraryViewModel.formatTime(time)),
              ),
            ),
          ],
        ),
        if (timeChanged)
          _was(
            context,
            '${ItineraryViewModel.formatDay(o.time)}, '
            '${ItineraryViewModel.formatTime(o.time)}',
          ),
        const SizedBox(height: 16),
        TextField(
          controller: meetingPoint,
          decoration: _decoration(context, 'Meeting point', placeWas),
          textCapitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: 16),
        Text('Category', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in ItineraryCategory.values)
              ChoiceChip(
                avatar: Icon(c.icon, color: c.color),
                label: Text(c.label),
                selected: c == category,
                onSelected: (_) => onCategoryChanged(c),
              ),
          ],
        ),
        if (categoryChanged) _was(context, o.category.label),
      ],
    );
  }
}
