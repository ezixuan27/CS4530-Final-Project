import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import '../../../routes.dart';
import '../view_models/itinerary_view_model.dart';
import 'item_form.dart';

/// Organizer's page to add an item, or edit or delete [editing].
class ItemFormScreen extends StatefulWidget {
  const ItemFormScreen({super.key, this.editing});

  final ItineraryItem? editing;

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  late final _title = TextEditingController(text: widget.editing?.title);
  late final _meetingPoint = TextEditingController(
    text: widget.editing?.meetingPoint,
  );
  late DateTime _time =
      widget.editing?.time ?? context.read<ItineraryViewModel>().newItemTime;
  late ItineraryCategory _category =
      widget.editing?.category ?? ItineraryCategory.other;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _meetingPoint.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<ItineraryViewModel>();
    final editing = widget.editing;
    final error = editing == null
        ? await vm.addItem(
            title: _title.text,
            time: _time,
            meetingPoint: _meetingPoint.text,
            category: _category,
          )
        : await vm.editItem(
            editing,
            title: _title.text,
            time: _time,
            meetingPoint: _meetingPoint.text,
            category: _category,
          );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _error = error);
    }
  }

  Future<void> _delete(ItineraryItem item) async {
    final vm = context.read<ItineraryViewModel>();
    final pending = vm.pendingCountFor(item.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this item?'),
        content: Text(
          pending == 0
              ? '"${item.title}" will be removed for everyone.'
              : '"${item.title}" will be removed for everyone, and its '
                    '$pending pending ${pending == 1 ? 'suggestion' : 'suggestions'} '
                    'will be declined.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await vm.deleteItem(item);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ItineraryViewModel>();
    final editing = widget.editing;
    final pending = editing == null ? 0 : vm.pendingCountFor(editing.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(editing == null ? 'Add item' : 'Edit item'),
        actions: [
          if (editing != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: vm.isSaving ? null : () => _delete(editing),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // editing isn't blocked; this just points to the suggestions
          if (pending > 0)
            Card(
              child: ListTile(
                leading: const Icon(Icons.rate_review),
                title: Text(
                  '$pending pending ${pending == 1 ? 'suggestion' : 'suggestions'}',
                ),
                trailing: TextButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    Routes.reviewSuggestions,
                    arguments: vm.tripId,
                  ),
                  child: const Text('Review'),
                ),
              ),
            ),
          ItemFormFields(
            title: _title,
            meetingPoint: _meetingPoint,
            time: _time,
            onTimeChanged: (t) => setState(() => _time = t),
            category: _category,
            onCategoryChanged: (c) => setState(() => _category = c),
            firstDate: vm.firstAllowedDay,
            lastDate: vm.lastAllowedDay,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: vm.isSaving ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
