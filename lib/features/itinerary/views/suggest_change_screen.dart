import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import '../data/itinerary_repository.dart';
import '../view_models/itinerary_view_model.dart';
import '../view_models/suggest_change_view_model.dart';
import 'category_style.dart';
import 'change_summary.dart';
import 'item_form.dart';

/// Route argument for Suggest Change: which item in which trip.
class SuggestChangeArgs {
  final String tripId;
  final String itemId;

  const SuggestChangeArgs({required this.tripId, required this.itemId});
}

/// Lets a member suggest new values for an item, then edit or withdraw it
/// while it's pending (Story 4).
class SuggestChangeScreen extends StatelessWidget {
  const SuggestChangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is! SuggestChangeArgs) {
      return Scaffold(
        appBar: AppBar(title: const Text('Suggest Change')),
        body: const Center(child: Text('No item selected.')),
      );
    }
    return ChangeNotifierProvider(
      create: (context) => SuggestChangeViewModel(
        repository: context.read<ItineraryRepository>(),
        trips: context.read<TripRepository>(),
        auth: context.read<AuthService>(),
        tripId: args.tripId,
        itemId: args.itemId,
      ),
      child: const _SuggestChangeView(),
    );
  }
}

class _SuggestChangeView extends StatefulWidget {
  const _SuggestChangeView();

  @override
  State<_SuggestChangeView> createState() => _SuggestChangeViewState();
}

class _SuggestChangeViewState extends State<_SuggestChangeView> {
  final _title = TextEditingController();
  final _meetingPoint = TextEditingController();
  final _note = TextEditingController();
  late DateTime _time;
  late ItineraryCategory _category;
  bool _filled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // rebuild while typing so changed fields light up
    _title.addListener(_refresh);
    _meetingPoint.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _meetingPoint.dispose();
    _note.dispose();
    super.dispose();
  }

  // fill the form once, when the data first arrives
  void _fillOnce(SuggestChangeViewModel vm) {
    final draft = vm.draft;
    if (_filled || draft == null) return;
    _filled = true;
    _title.text = draft.title;
    _meetingPoint.text = draft.meetingPoint;
    _time = draft.time;
    _category = draft.category;
    _note.text = vm.myPending?.note ?? '';
  }

  void _done(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    Navigator.pop(context);
  }

  Future<void> _submit() async {
    final vm = context.read<SuggestChangeViewModel>();
    final updating = vm.myPending != null;
    final error = await vm.submit(
      title: _title.text,
      time: _time,
      meetingPoint: _meetingPoint.text,
      category: _category,
      note: _note.text,
    );
    if (!mounted) return;
    if (error == null) {
      _done(updating ? 'Suggestion updated.' : 'Suggestion sent.');
    } else {
      setState(() => _error = error);
    }
  }

  Future<void> _withdraw() async {
    final vm = context.read<SuggestChangeViewModel>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw your suggestion?'),
        content: const Text('The organizer will no longer see it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await vm.withdraw();
    if (!mounted) return;
    if (error == null) {
      _done('Suggestion withdrawn.');
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SuggestChangeViewModel>();
    return Scaffold(
      appBar: AppBar(title: const Text('Suggest Change')),
      body: _buildBody(context, vm),
    );
  }

  Widget _buildBody(BuildContext context, SuggestChangeViewModel vm) {
    if (vm.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final loadError = vm.loadError;
    if (loadError != null) {
      return _Message(loadError);
    }
    if (vm.trip == null) {
      return const Center(child: Text('Trip not found.'));
    }
    if (vm.isOrganizer) {
      return const _Message('Organizers can edit items directly.');
    }
    final item = vm.item;
    if (item == null) {
      return const _Message('This item was deleted.');
    }
    _fillOnce(vm);
    final pending = vm.myPending;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Current plan', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        _CurrentPlan(item: item),
        if (pending != null)
          Card(
            color: theme.colorScheme.primaryContainer,
            child: const ListTile(
              leading: Icon(Icons.hourglass_top),
              title: Text('Your suggestion is pending'),
              subtitle: Text('Change it below, or withdraw it.'),
            ),
          ),
        const SizedBox(height: 16),
        Text('Your suggestion', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        ItemFormFields(
          original: item,
          title: _title,
          meetingPoint: _meetingPoint,
          time: _time,
          onTimeChanged: (t) => setState(() => _time = t),
          category: _category,
          onCategoryChanged: (c) => setState(() => _category = c),
          firstDate: vm.firstAllowedDay,
          lastDate: vm.lastAllowedDay,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
          textCapitalization: TextCapitalization.sentences,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: vm.isSaving ? null : _submit,
          child: Text(pending == null ? 'Submit' : 'Update suggestion'),
        ),
        if (pending != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: vm.isSaving ? null : _withdraw,
              child: const Text('Withdraw'),
            ),
          ),
        if (vm.myHistory.isNotEmpty) ...[
          const SizedBox(height: 32),
          Text('Your past suggestions', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final request in vm.myHistory)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusChip(status: request.status),
                    const SizedBox(height: 8),
                    ChangeSummary(request: request),
                    if (request.note != null)
                      Text(
                        '"${request.note}"',
                        style: const TextStyle(fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// The item as it is now, read-only.
class _CurrentPlan extends StatelessWidget {
  const _CurrentPlan({required this.item});

  final ItineraryItem item;

  @override
  Widget build(BuildContext context) {
    final category = item.category;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: category.color.withAlpha(40),
          child: Icon(category.icon, color: category.color),
        ),
        title: Text(item.title),
        subtitle: Text(
          '${ItineraryViewModel.formatDay(item.time)}, '
          '${ItineraryViewModel.formatTime(item.time)}\n'
          '${item.meetingPoint}',
        ),
        isThreeLine: true,
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
