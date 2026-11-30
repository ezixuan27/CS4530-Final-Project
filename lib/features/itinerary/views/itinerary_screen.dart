import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/itinerary_item.dart';
import '../../../routes.dart';
import '../data/itinerary_repository.dart';
import '../view_models/itinerary_view_model.dart';
import 'category_style.dart';
import 'item_form_screen.dart';
import 'suggest_change_screen.dart';

/// Shows the trip's plan day by day, where the organizer can add, edit, and
/// delete items (Story 5).
class ItineraryScreen extends StatelessWidget {
  const ItineraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tripId = ModalRoute.of(context)?.settings.arguments;
    if (tripId is! String) {
      return Scaffold(
        appBar: AppBar(title: const Text('Itinerary')),
        body: const Center(child: Text('No trip selected.')),
      );
    }
    return ChangeNotifierProvider(
      create: (context) => ItineraryViewModel(
        repository: context.read<ItineraryRepository>(),
        trips: context.read<TripRepository>(),
        auth: context.read<AuthService>(),
        tripId: tripId,
      ),
      child: const _ItineraryView(),
    );
  }
}

class _ItineraryView extends StatelessWidget {
  const _ItineraryView();

  void _openForm(BuildContext context, {ItineraryItem? editing}) {
    final vm = context.read<ItineraryViewModel>();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChangeNotifierProvider.value(
          value: vm,
          child: ItemFormScreen(editing: editing),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ItineraryViewModel>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Itinerary'),
        actions: [
          // always there, so past suggestions can be seen with none pending
          if (vm.isOrganizer)
            IconButton(
              tooltip: 'Suggestion history',
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.pushNamed(
                context,
                Routes.reviewSuggestions,
                arguments: vm.tripId,
              ),
            ),
        ],
      ),
      floatingActionButton: vm.isOrganizer
          ? FloatingActionButton(
              tooltip: 'Add item',
              onPressed: () => _openForm(context),
              child: const Icon(Icons.add),
            )
          : null,
      body: _buildBody(context, vm),
    );
  }

  Widget _buildBody(BuildContext context, ItineraryViewModel vm) {
    if (vm.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final loadError = vm.loadError;
    if (loadError != null) {
      return Center(child: Text(loadError));
    }
    final day = vm.selectedDay;
    if (vm.trip == null || day == null) {
      return const Center(child: Text('Trip not found.'));
    }
    final items = vm.itemsFor(day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vm.isOrganizer && vm.pendingCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.rate_review),
                title: const Text('Review suggestions'),
                trailing: Badge(
                  label: Text('${vm.pendingCount}'),
                  child: const Icon(Icons.chevron_right),
                ),
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.reviewSuggestions,
                  arguments: vm.tripId,
                ),
              ),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              for (final d in vm.days)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(vm.dayLabel(d)),
                    selected: d == day,
                    onSelected: (_) => vm.selectDay(d),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            vm.isOutsideTrip(day)
                ? '${vm.dayLabel(day)} the trip'
                : ItineraryViewModel.formatDay(day),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    vm.isOrganizer
                        ? 'Nothing planned yet. Tap + to add an item.'
                        : 'Nothing planned for this day yet.',
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                  children: [
                    for (final item in items)
                      _ItemCard(
                        item: item,
                        myPending: vm.hasMyPending(item.id),
                        showDate: vm.isOutsideTrip(day),
                        onTap: vm.isOrganizer
                            ? () => _openForm(context, editing: item)
                            : () => Navigator.pushNamed(
                                context,
                                Routes.suggestChange,
                                arguments: SuggestChangeArgs(
                                  tripId: vm.tripId,
                                  itemId: item.id,
                                ),
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.myPending,
    required this.showDate,
    required this.onTap,
  });

  final ItineraryItem item;
  final bool myPending;
  // Before / After mix several dates, so their cards show the date too
  final bool showDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = item.category;
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: category.color.withAlpha(40),
          child: Icon(category.icon, color: category.color),
        ),
        title: Text(item.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.place_outlined, size: 14),
                const SizedBox(width: 4),
                Flexible(child: Text(item.meetingPoint)),
              ],
            ),
            if (myPending)
              Row(
                children: [
                  Icon(
                    Icons.hourglass_top,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Suggestion pending',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  ),
                ],
              ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showDate)
              Text(
                ItineraryViewModel.formatMonthDay(item.time),
                style: theme.textTheme.bodySmall,
              ),
            Text(
              ItineraryViewModel.formatTime(item.time),
              style: theme.textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}
