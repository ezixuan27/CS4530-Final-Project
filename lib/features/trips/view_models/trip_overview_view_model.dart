import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/trip.dart';
import 'create_trip_view_model.dart';

/// State for the trip overview (Story 6). Watches the trip live, so the
/// member count updates when someone joins.
class TripOverviewViewModel extends ChangeNotifier {
  TripOverviewViewModel({
    required TripRepository repository,
    required AuthService auth,
    required this.tripId,
  }) : _userId = auth.currentUser.id {
    _subscription = repository.watchTrip(tripId).listen(
      (trip) {
        _trip = trip;
        _loadError = null;
        _isLoading = false;
        notifyListeners();
      },
      // if an error comes in, stop loading so it doesn't spin forever
      onError: (Object _) {
        _loadError = 'Could not load this trip. Try again later.';
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  final String tripId;
  final String _userId;
  late final StreamSubscription<Trip?> _subscription;

  bool _isLoading = true;
  Trip? _trip;
  String? _loadError;

  bool get isLoading => _isLoading;

  /// Set if the trip failed to load.
  String? get loadError => _loadError;

  /// Null if the trip doesn't exist or I'm not in it.
  Trip? get trip => _trip?.roleOf(_userId) == null ? null : _trip;

  bool get isOrganizer => _trip?.roleOf(_userId) == TripRole.organizer;

  /// e.g. "Apr 10, 2027 – Apr 18, 2027"
  String get dates {
    final t = _trip!;
    return '${CreateTripViewModel.formatDate(t.startDate)} – '
        '${CreateTripViewModel.formatDate(t.endDate)}';
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
