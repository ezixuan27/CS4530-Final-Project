import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/change_request.dart';
import '../../../models/itinerary_item.dart';
import '../../../models/trip.dart';
import '../data/itinerary_repository.dart';
import 'itinerary_view_model.dart';

/// One changed field of a suggestion, compared with the item as it is now.
class FieldChange {
  final String label;
  final String current;
  final String proposed;

  /// What the member saw when suggesting, if the item changed since.
  final String? saw;

  const FieldChange({
    required this.label,
    required this.current,
    required this.proposed,
    this.saw,
  });

  /// The item already has the proposed value.
  bool get alreadyMatches => current == proposed;
}

/// An item and its pending suggestions; [item] is null if it was deleted.
class SuggestionGroup {
  final ItineraryItem? item;
  final List<ChangeRequest> requests;

  const SuggestionGroup(this.item, this.requests);
}

/// State and logic for the organizer's Review Suggestions screen (Story 5).
class ReviewSuggestionsViewModel extends ChangeNotifier {
  ReviewSuggestionsViewModel({
    required ItineraryRepository repository,
    required TripRepository trips,
    required AuthService auth,
    required this.tripId,
  }) : _repository = repository,
       _userId = auth.currentUser.id {
    _itemsSub = repository.watchItems(tripId).listen((items) {
      _items = items;
      _itemsLoaded = true;
      _notify();
    }, onError: _onLoadError);
    _requestsSub = repository.watchChangeRequests(tripId).listen((requests) {
      _requests = requests;
      _requestsLoaded = true;
      _notify();
    }, onError: _onLoadError);
    _tripSub = trips.watchTrip(tripId).listen((trip) {
      _trip = trip;
      _tripLoaded = true;
      _notify();
    }, onError: _onLoadError);
  }

  final String tripId;
  final ItineraryRepository _repository;
  final String _userId;
  late final StreamSubscription<List<ItineraryItem>> _itemsSub;
  late final StreamSubscription<List<ChangeRequest>> _requestsSub;
  late final StreamSubscription<Trip?> _tripSub;

  List<ItineraryItem> _items = const [];
  List<ChangeRequest> _requests = const [];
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

  bool get isOrganizer => _trip?.roleOf(_userId) == TripRole.organizer;

  ItineraryItem? itemFor(String itemId) =>
      _items.where((i) => i.id == itemId).firstOrNull;

  /// Pending suggestions grouped by item, in itinerary order, oldest
  /// suggestion first; deleted items go last.
  List<SuggestionGroup> get pendingGroups {
    final byItem = <String, List<ChangeRequest>>{};
    for (final r in _requests.reversed.where((r) => r.isPending)) {
      byItem.putIfAbsent(r.itemId, () => []).add(r);
    }
    return [
      for (final item in _items)
        if (byItem.containsKey(item.id))
          SuggestionGroup(item, byItem[item.id]!),
      for (final entry in byItem.entries)
        if (itemFor(entry.key) == null) SuggestionGroup(null, entry.value),
    ];
  }

  int get pendingCount => _requests.where((r) => r.isPending).length;

  /// Approved and declined suggestions, newest first.
  List<ChangeRequest> get history =>
      _requests.where((r) => !r.isPending).toList();

  /// The fields [request] changes, against the item as it is now.
  List<FieldChange> changesFor(ChangeRequest request) {
    final item = itemFor(request.itemId);
    String time(DateTime t) =>
        '${ItineraryViewModel.formatDay(t)}, ${ItineraryViewModel.formatTime(t)}';
    FieldChange change(
      String label,
      String? current,
      String original,
      String proposed,
    ) {
      final now = current ?? original;
      return FieldChange(
        label: label,
        current: now,
        proposed: proposed,
        saw: original == now ? null : original,
      );
    }

    return [
      for (final field in request.changedFields)
        switch (field) {
          ItineraryField.title => change(
            'Title',
            item?.title,
            request.originalTitle,
            request.proposedTitle!,
          ),
          ItineraryField.time => change(
            'Time',
            item == null ? null : time(item.time),
            time(request.originalTime),
            time(request.proposedTime!),
          ),
          ItineraryField.meetingPoint => change(
            'Meeting point',
            item?.meetingPoint,
            request.originalMeetingPoint,
            request.proposedMeetingPoint!,
          ),
          ItineraryField.category => change(
            'Category',
            item?.category.label,
            request.originalCategory.label,
            request.proposedCategory!.label,
          ),
        },
    ];
  }

  /// Applies [request] to its item and marks it approved (organizer only).
  /// Returns an error message to show, or null on success.
  Future<String?> approve(ChangeRequest request) async {
    if (!isOrganizer) return 'Only the organizer can review suggestions.';
    if (itemFor(request.itemId) == null) return 'This item was deleted.';
    return _save(
      () => _repository.approveChange(tripId: tripId, requestId: request.id),
    );
  }

  /// Marks [request] declined and leaves the item as is (organizer only).
  /// Returns an error message to show, or null on success.
  Future<String?> decline(ChangeRequest request) async {
    if (!isOrganizer) return 'Only the organizer can review suggestions.';
    return _save(
      () => _repository.declineChange(tripId: tripId, requestId: request.id),
    );
  }

  // e.g. permission-denied once Firestore test mode expires; stop the spinner
  void _onLoadError(Object _) {
    _loadError = 'Could not load suggestions. Try again later.';
    _itemsLoaded = true;
    _requestsLoaded = true;
    _tripLoaded = true;
    _notify();
  }

  Future<String?> _save(Future<void> Function() action) async {
    // not null, so a second tap isn't reported as done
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
