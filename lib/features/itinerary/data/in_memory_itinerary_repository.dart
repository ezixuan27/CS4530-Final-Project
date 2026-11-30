import 'dart:async';

import '../../../models/change_request.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import 'itinerary_repository.dart';

/// Fake for tests: data lives in memory and is lost on restart.
class InMemoryItineraryRepository implements ItineraryRepository {
  final List<ItineraryItem> _items = [];
  final List<ChangeRequest> _requests = [];
  final StreamController<void> _changes = StreamController.broadcast();
  int _nextId = 1;

  /// Emits [snapshot] now and again after every change.
  Stream<T> _watch<T>(T Function() snapshot) {
    StreamSubscription<void>? changesSub;
    late final StreamController<T> controller;
    controller = StreamController(
      onListen: () {
        controller.add(snapshot());
        changesSub = _changes.stream.listen((_) => controller.add(snapshot()));
      },
      onCancel: () => changesSub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Stream<List<ItineraryItem>> watchItems(String tripId) => _watch(
    () => List.unmodifiable(
      _items.where((i) => i.tripId == tripId).toList()
        ..sort((a, b) => a.time.compareTo(b.time)),
    ),
  );

  @override
  Stream<List<ChangeRequest>> watchChangeRequests(String tripId) => _watch(
    () => List.unmodifiable(
      _requests.where((r) => r.tripId == tripId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
    ),
  );

  @override
  Future<void> addItem({
    required String tripId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    _items.add(
      ItineraryItem(
        id: 'item${_nextId++}',
        tripId: tripId,
        title: title,
        time: time,
        meetingPoint: meetingPoint,
        category: category,
      ),
    );
    _changes.add(null);
  }

  @override
  Future<void> updateItem({
    required String tripId,
    required String itemId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    final index = _itemIndex(tripId, itemId);
    _items[index] = _items[index].copyWith(
      title: title,
      time: time,
      meetingPoint: meetingPoint,
      category: category,
    );
    _changes.add(null);
  }

  @override
  Future<void> deleteItem({
    required String tripId,
    required String itemId,
  }) async {
    _items.removeWhere((i) => i.tripId == tripId && i.id == itemId);
    for (var i = 0; i < _requests.length; i++) {
      final r = _requests[i];
      if (r.tripId == tripId && r.itemId == itemId && r.isPending) {
        _requests[i] = _copy(r, status: ChangeStatus.declined);
      }
    }
    _changes.add(null);
  }

  @override
  Future<void> suggestChange({
    required String tripId,
    required String itemId,
    required String proposedBy,
    required String proposedByName,
    required ChangeProposal proposal,
  }) async {
    if (!proposal.hasChanges) throw ArgumentError('Nothing to change');
    final item = _items[_itemIndex(tripId, itemId)];
    final hasPending = _requests.any(
      (r) =>
          r.tripId == tripId &&
          r.itemId == itemId &&
          r.proposedBy == proposedBy &&
          r.isPending,
    );
    if (hasPending) throw StateError('Already has a pending suggestion');

    final now = DateTime.now();
    _requests.add(
      _withProposal(
        ChangeRequest(
          id: 'request${_nextId++}',
          tripId: tripId,
          itemId: itemId,
          proposedBy: proposedBy,
          proposedByName: proposedByName,
          createdAt: now,
          updatedAt: now,
          originalTitle: item.title,
          originalTime: item.time,
          originalMeetingPoint: item.meetingPoint,
          originalCategory: item.category,
        ),
        proposal,
        item,
        now,
      ),
    );
    _changes.add(null);
  }

  @override
  Future<void> updateSuggestion({
    required String tripId,
    required String requestId,
    required ChangeProposal proposal,
  }) async {
    if (!proposal.hasChanges) throw ArgumentError('Nothing to change');
    final index = _pendingIndex(tripId, requestId);
    final request = _requests[index];
    final item = _items[_itemIndex(tripId, request.itemId)];
    _requests[index] = _withProposal(request, proposal, item, DateTime.now());
    _changes.add(null);
  }

  @override
  Future<void> withdrawSuggestion({
    required String tripId,
    required String requestId,
  }) async {
    _requests.removeAt(_pendingIndex(tripId, requestId));
    _changes.add(null);
  }

  @override
  Future<void> approveChange({
    required String tripId,
    required String requestId,
  }) async {
    final index = _pendingIndex(tripId, requestId);
    final request = _requests[index];
    final itemIndex = _itemIndex(tripId, request.itemId);
    _items[itemIndex] = request.applyTo(_items[itemIndex]);
    _requests[index] = _copy(request, status: ChangeStatus.approved);
    _changes.add(null);
  }

  @override
  Future<void> declineChange({
    required String tripId,
    required String requestId,
  }) async {
    final index = _pendingIndex(tripId, requestId);
    _requests[index] = _copy(_requests[index], status: ChangeStatus.declined);
    _changes.add(null);
  }

  int _itemIndex(String tripId, String itemId) {
    final index = _items.indexWhere(
      (i) => i.tripId == tripId && i.id == itemId,
    );
    if (index == -1) throw StateError('Item $itemId not found');
    return index;
  }

  int _pendingIndex(String tripId, String requestId) {
    final index = _requests.indexWhere(
      (r) => r.tripId == tripId && r.id == requestId,
    );
    if (index == -1) throw StateError('Request $requestId not found');
    if (!_requests[index].isPending) {
      throw StateError('Request $requestId is no longer pending');
    }
    return index;
  }

  /// [request] with [proposal]'s values and a fresh snapshot of [item].
  ChangeRequest _withProposal(
    ChangeRequest request,
    ChangeProposal proposal,
    ItineraryItem item,
    DateTime updatedAt,
  ) => ChangeRequest(
    id: request.id,
    tripId: request.tripId,
    itemId: request.itemId,
    proposedBy: request.proposedBy,
    proposedByName: request.proposedByName,
    createdAt: request.createdAt,
    updatedAt: updatedAt,
    status: request.status,
    originalTitle: item.title,
    originalTime: item.time,
    originalMeetingPoint: item.meetingPoint,
    originalCategory: item.category,
    proposedTitle: proposal.title,
    proposedTime: proposal.time,
    proposedMeetingPoint: proposal.meetingPoint,
    proposedCategory: proposal.category,
    note: proposal.note,
  );

  ChangeRequest _copy(ChangeRequest r, {required ChangeStatus status}) =>
      ChangeRequest(
        id: r.id,
        tripId: r.tripId,
        itemId: r.itemId,
        proposedBy: r.proposedBy,
        proposedByName: r.proposedByName,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        status: status,
        originalTitle: r.originalTitle,
        originalTime: r.originalTime,
        originalMeetingPoint: r.originalMeetingPoint,
        originalCategory: r.originalCategory,
        proposedTitle: r.proposedTitle,
        proposedTime: r.proposedTime,
        proposedMeetingPoint: r.proposedMeetingPoint,
        proposedCategory: r.proposedCategory,
        note: r.note,
      );
}
