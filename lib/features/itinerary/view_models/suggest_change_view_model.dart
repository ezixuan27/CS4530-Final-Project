import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/change_request.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import '../../../models/trip.dart';
import '../data/itinerary_repository.dart';
import 'itinerary_view_model.dart';

/// State and logic for suggesting a change to one item (Story 4).
class SuggestChangeViewModel extends ChangeNotifier {
  SuggestChangeViewModel({
    required ItineraryRepository repository,
    required TripRepository trips,
    required AuthService auth,
    required this.tripId,
    required this.itemId,
  }) : _repository = repository,
       _userId = auth.currentUser.id,
       _userName = auth.currentUser.name {
    _itemsSub = repository.watchItems(tripId).listen((items) {
      _item = items.where((i) => i.id == itemId).firstOrNull;
      _itemsLoaded = true;
      _notify();
    }, onError: _onLoadError);
    _requestsSub = repository.watchChangeRequests(tripId).listen((requests) {
      _mine = requests
          .where((r) => r.itemId == itemId && r.proposedBy == _userId)
          .toList();
      _requestsLoaded = true;
      _notify();
    }, onError: _onLoadError);
    _tripSub = trips.watchTrip(tripId).listen((trip) {
      _trip = trip;
      _tripLoaded = true;
      _notify();
    }, onError: _onLoadError);
  }

  // e.g. permission-denied once Firestore test mode expires; stop the spinner
  void _onLoadError(Object _) {
    _loadError = 'Could not load this item. Try again later.';
    _itemsLoaded = true;
    _requestsLoaded = true;
    _tripLoaded = true;
    _notify();
  }

  final String tripId;
  final String itemId;
  final ItineraryRepository _repository;
  final String _userId;
  final String _userName;
  late final StreamSubscription<List<ItineraryItem>> _itemsSub;
  late final StreamSubscription<List<ChangeRequest>> _requestsSub;
  late final StreamSubscription<Trip?> _tripSub;

  ItineraryItem? _item;
  List<ChangeRequest> _mine = const [];
  Trip? _trip;
  bool _itemsLoaded = false;
  bool _requestsLoaded = false;
  bool _tripLoaded = false;
  bool _isSaving = false;
  bool _disposed = false;
  String? _loadError;

  bool get isLoading => !_itemsLoaded || !_requestsLoaded || !_tripLoaded;
  bool get isSaving => _isSaving;

  /// Set if any of the live data failed to load.
  String? get loadError => _loadError;

  /// Null if the item was deleted.
  ItineraryItem? get item => _item;

  /// Null if the trip doesn't exist or this user isn't in it.
  Trip? get trip => _trip?.roleOf(_userId) == null ? null : _trip;

  bool get isOrganizer => _trip?.roleOf(_userId) == TripRole.organizer;

  /// My pending suggestion for this item, if any.
  ChangeRequest? get myPending => _mine.where((r) => r.isPending).firstOrNull;

  /// My approved and declined suggestions for this item, newest first.
  List<ChangeRequest> get myHistory =>
      _mine.where((r) => !r.isPending).toList();

  /// What the form starts with: my pending suggestion on top of the item.
  ItineraryItem? get draft {
    final current = _item;
    if (current == null) return null;
    return myPending?.applyTo(current) ?? current;
  }

  DateTime get firstAllowedDay {
    final start = trip?.startDate ?? DateTime.now();
    return DateTime(
      start.year,
      start.month,
      start.day - ItineraryViewModel.allowedDaysOutsideTrip,
    );
  }

  DateTime get lastAllowedDay {
    final end = trip?.endDate ?? DateTime.now();
    return DateTime(
      end.year,
      end.month,
      end.day + ItineraryViewModel.allowedDaysOutsideTrip,
    );
  }

  /// Sends the fields that differ from the item, or updates my pending one.
  /// Returns an error message to show, or null on success.
  Future<String?> submit({
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
    String note = '',
  }) async {
    final current = _item;
    if (current == null) return 'This item was deleted.';
    if (isOrganizer) return 'Organizers can edit the item directly.';
    final error = ItineraryViewModel.validateFields(
      title: title,
      time: time,
      meetingPoint: meetingPoint,
      firstDay: firstAllowedDay,
      lastDay: lastAllowedDay,
    );
    if (error != null) return error;

    final newTitle = title.trim();
    final newPlace = meetingPoint.trim();
    final proposal = ChangeProposal(
      title: newTitle == current.title ? null : newTitle,
      time: time == current.time ? null : time,
      meetingPoint: newPlace == current.meetingPoint ? null : newPlace,
      category: category == current.category ? null : category,
      note: note.trim().isEmpty ? null : note.trim(),
    );
    if (!proposal.hasChanges) return 'Change at least one field.';

    final pending = myPending;
    return _save(
      () => pending == null
          ? _repository.suggestChange(
              tripId: tripId,
              itemId: itemId,
              proposedBy: _userId,
              proposedByName: _userName,
              proposal: proposal,
            )
          : _repository.updateSuggestion(
              tripId: tripId,
              requestId: pending.id,
              proposal: proposal,
            ),
    );
  }

  /// Deletes my pending suggestion.
  /// Returns an error message to show, or null on success.
  Future<String?> withdraw() async {
    final pending = myPending;
    if (pending == null) return 'You have no pending suggestion.';
    return _save(
      () =>
          _repository.withdrawSuggestion(tripId: tripId, requestId: pending.id),
    );
  }

  Future<String?> _save(Future<void> Function() action) async {
    // not null, or the screen would treat the ignored tap as done and pop
    if (_isSaving) return 'Already saving.';
    _isSaving = true;
    _notify();
    try {
      await action();
      return null;
    } catch (_) {
      return 'Could not save. Try again.';
    } finally {
      _isSaving = false;
      _notify();
    }
  }

  // the screen can close while saving
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _itemsSub.cancel();
    _requestsSub.cancel();
    _tripSub.cancel();
    super.dispose();
  }
}
