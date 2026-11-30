import 'package:flutter/material.dart';

import '../../../models/itinerary_category.dart';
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
  });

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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: title,
          decoration: const InputDecoration(labelText: 'Title'),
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
        const SizedBox(height: 16),
        TextField(
          controller: meetingPoint,
          decoration: const InputDecoration(labelText: 'Meeting point'),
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
      ],
    );
  }
}
