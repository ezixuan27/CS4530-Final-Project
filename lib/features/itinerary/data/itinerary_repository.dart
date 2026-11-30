import '../../../models/change_request.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';

/// The new values a member suggests for an item; null fields stay the same.
class ChangeProposal {
  final String? title;
  final DateTime? time;
  final String? meetingPoint;
  final ItineraryCategory? category;
  final String? note;

  const ChangeProposal({
    this.title,
    this.time,
    this.meetingPoint,
    this.category,
    this.note,
  });

  bool get hasChanges =>
      title != null || time != null || meetingPoint != null || category != null;
}

/// Data access for a trip's itinerary and change requests (Stories 4, 5).
abstract class ItineraryRepository {
  /// The trip's items, earliest first. Updates live (10-second sync NFR).
  Stream<List<ItineraryItem>> watchItems(String tripId);

  /// The trip's change requests, newest first. Updates live.
  Stream<List<ChangeRequest>> watchChangeRequests(String tripId);

  Future<void> addItem({
    required String tripId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  });

  /// Throws if the item doesn't exist.
  Future<void> updateItem({
    required String tripId,
    required String itemId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  });

  /// Deletes the item and declines its pending requests.
  Future<void> deleteItem({required String tripId, required String itemId});

  /// Throws if the item doesn't exist, [proposal] has no changes, or the
  /// member already has a pending request for this item.
  Future<void> suggestChange({
    required String tripId,
    required String itemId,
    required String proposedBy,
    required String proposedByName,
    required ChangeProposal proposal,
  });

  /// Replaces a pending request's proposal. Throws if it isn't pending.
  Future<void> updateSuggestion({
    required String tripId,
    required String requestId,
    required ChangeProposal proposal,
  });

  /// Deletes a pending request. Throws if it isn't pending.
  Future<void> withdrawSuggestion({
    required String tripId,
    required String requestId,
  });

  /// Applies the request to its item and marks it approved, in one operation.
  /// Throws if it isn't pending or the item is gone.
  Future<void> approveChange({
    required String tripId,
    required String requestId,
  });

  /// Marks a pending request declined. Throws if it isn't pending.
  Future<void> declineChange({
    required String tripId,
    required String requestId,
  });
}
