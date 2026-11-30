import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/change_request.dart';
import '../data/itinerary_repository.dart';
import '../view_models/itinerary_view_model.dart';
import '../view_models/review_suggestions_view_model.dart';
import 'category_style.dart';
import 'change_summary.dart';

/// Lets the organizer approve or decline members' suggestions, grouped by
/// item (Story 5).
class ReviewSuggestionsScreen extends StatelessWidget {
  const ReviewSuggestionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tripId = ModalRoute.of(context)?.settings.arguments;
    if (tripId is! String) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review Suggestions')),
        body: const Center(child: Text('No trip selected.')),
      );
    }
    return ChangeNotifierProvider(
      create: (context) => ReviewSuggestionsViewModel(
        repository: context.read<ItineraryRepository>(),
        trips: context.read<TripRepository>(),
        auth: context.read<AuthService>(),
        tripId: tripId,
      ),
      child: const _ReviewView(),
    );
  }
}

class _ReviewView extends StatelessWidget {
  const _ReviewView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSuggestionsViewModel>();
    final message = vm.isLoading
        ? null
        : vm.loadError ??
              (vm.isOrganizer
                  ? null
                  : 'Only the organizer can review suggestions.');
    if (vm.isLoading || message != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review Suggestions')),
        body: vm.isLoading
            ? const Center(child: CircularProgressIndicator())
            : _Message(message!),
      );
    }
    // built after loading, so it can open on History when nothing is pending
    return DefaultTabController(
      length: 2,
      initialIndex: vm.pendingCount == 0 ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Review Suggestions'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Pending (${vm.pendingCount})'),
              const Tab(text: 'History'),
            ],
          ),
        ),
        body: const TabBarView(children: [_PendingTab(), _HistoryTab()]),
      ),
    );
  }
}

class _PendingTab extends StatelessWidget {
  const _PendingTab();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSuggestionsViewModel>();
    final groups = vm.pendingGroups;
    if (groups.isEmpty) return const _Message('No pending suggestions.');
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final group in groups) ...[
          _ItemHeader(group: group),
          for (final request in group.requests)
            _SuggestionCard(request: request, itemDeleted: group.item == null),
          const SizedBox(height: 16),
        ],
        if (groups.any((g) => g.requests.length > 1))
          Text(
            'If two suggestions change the same field, approve the one you '
            'want and decline the other.',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.group});

  final SuggestionGroup group;

  @override
  Widget build(BuildContext context) {
    final item = group.item;
    final theme = Theme.of(context);
    if (item == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          'Deleted item',
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(item.category.icon, color: item.category.color),
          const SizedBox(width: 8),
          Expanded(child: Text(item.title, style: theme.textTheme.titleMedium)),
          Text(
            '${ItineraryViewModel.formatMonthDay(item.time)}, '
            '${ItineraryViewModel.formatTime(item.time)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.request, required this.itemDeleted});

  final ChangeRequest request;
  final bool itemDeleted;

  Future<void> _run(
    BuildContext context,
    Future<String?> Function() action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await action();
    messenger.showSnackBar(SnackBar(content: Text(error ?? done)));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSuggestionsViewModel>();
    final theme = Theme.of(context);
    final changes = vm.changesFor(request);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${request.proposedByName} · ${_ago(request.updatedAt)}',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            for (final c in changes)
              _ChangeRow(change: c, by: request.proposedByName),
            if (request.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: NoteText(request.note!),
              ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: vm.isSaving
                      ? null
                      : () => _run(
                          context,
                          () => vm.decline(request),
                          'Suggestion declined.',
                        ),
                  child: const Text('Decline'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: vm.isSaving || itemDeleted
                      ? null
                      : () => _run(
                          context,
                          () => vm.approve(request),
                          'Approved. The itinerary is updated.',
                        ),
                  child: const Text('Approve'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One field's current → proposed value, with a note if the item changed
/// since the suggestion.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.change, required this.by});

  final FieldChange change;
  final String by;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.outline);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${change.label}: ',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: change.current, style: muted),
                const TextSpan(text: '  →  '),
                TextSpan(
                  text: change.proposed,
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (change.alreadyMatches)
            Text('Already matches', style: muted)
          else if (change.saw != null)
            Text(
              '$by saw: ${change.saw}',
              style: TextStyle(color: Colors.orange.shade800),
            ),
        ],
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReviewSuggestionsViewModel>();
    final history = vm.history;
    if (history.isEmpty) return const _Message('No reviewed suggestions yet.');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final request in history)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${request.proposedByName} · '
                          '${vm.itemFor(request.itemId)?.title ?? request.originalTitle}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      StatusChip(status: request.status),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ChangeSummary(request: request),
                ],
              ),
            ),
          ),
      ],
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

/// How long ago [time] was, in short form.
String _ago(DateTime time) {
  final d = DateTime.now().difference(time);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}
