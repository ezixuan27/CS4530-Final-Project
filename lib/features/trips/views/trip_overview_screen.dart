import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../routes.dart';
import '../view_models/trip_overview_view_model.dart';

/// Story 6 · Trip overview. Opened from My Trips and after joining.
/// Gets the trip id as the route argument.
class TripOverviewScreen extends StatelessWidget {
  const TripOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tripId = ModalRoute.of(context)?.settings.arguments as String?;
    if (tripId == null) return const _NotFound();
    return ChangeNotifierProvider(
      create: (context) => TripOverviewViewModel(
        repository: context.read<TripRepository>(),
        auth: context.read<AuthService>(),
        tripId: tripId,
      ),
      child: const _TripOverviewView(),
    );
  }
}

class _TripOverviewView extends StatelessWidget {
  const _TripOverviewView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TripOverviewViewModel>();
    if (vm.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final loadError = vm.loadError;
    if (loadError != null) return _NotFound(message: loadError);
    final trip = vm.trip;
    if (trip == null) return const _NotFound();

    final theme = Theme.of(context);
    final members = trip.memberIds.length;
    return Scaffold(
      appBar: AppBar(title: Text(trip.name)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(trip.destination, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(vm.dates),
          const SizedBox(height: 4),
          Text(
            '$members ${members == 1 ? 'member' : 'members'}',
            style: theme.textTheme.bodySmall,
          ),
          if (vm.isOrganizer) ...[
            const SizedBox(height: 4),
            Text(
              'Invite code: ${trip.inviteCode}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 24),
          _Entry(Icons.event_note, 'Itinerary', Routes.itinerary, trip.id),
          _Entry(Icons.how_to_vote, 'Polls', Routes.voteActivity, trip.id),
          _Entry(Icons.receipt_long, 'Expenses', Routes.expenses, trip.id),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.icon, this.label, this.route, this.tripId);

  final IconData icon;
  final String label;
  final String route;
  final String tripId;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pushNamed(context, route, arguments: tripId),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({this.message = 'Trip not found.'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trip')),
      body: Center(child: Text(message)),
    );
  }
}
