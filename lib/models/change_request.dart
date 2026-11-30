import 'itinerary_category.dart';
import 'itinerary_item.dart';

enum ChangeStatus { pending, approved, declined }

/// An itinerary item field a member can suggest a new value for.
enum ItineraryField { title, time, meetingPoint, category }

/// A member's suggested change to an itinerary item (Stories 4, 5).
/// A null `proposed` value means that field stays the same.
class ChangeRequest {
  final String id;
  final String tripId;
  final String itemId;
  final String proposedBy;
  final String proposedByName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ChangeStatus status;

  final String? proposedTitle;
  final DateTime? proposedTime;
  final String? proposedMeetingPoint;
  final ItineraryCategory? proposedCategory;

  /// The item's values when the suggestion was made, for "old → new".
  final String originalTitle;
  final DateTime originalTime;
  final String originalMeetingPoint;
  final ItineraryCategory originalCategory;

  final String? note;

  const ChangeRequest({
    required this.id,
    required this.tripId,
    required this.itemId,
    required this.proposedBy,
    required this.proposedByName,
    required this.createdAt,
    required this.updatedAt,
    required this.originalTitle,
    required this.originalTime,
    required this.originalMeetingPoint,
    required this.originalCategory,
    this.status = ChangeStatus.pending,
    this.proposedTitle,
    this.proposedTime,
    this.proposedMeetingPoint,
    this.proposedCategory,
    this.note,
  });

  bool get isPending => status == ChangeStatus.pending;

  /// The fields this request changes, in display order.
  List<ItineraryField> get changedFields => [
    if (proposedTitle != null) ItineraryField.title,
    if (proposedTime != null) ItineraryField.time,
    if (proposedMeetingPoint != null) ItineraryField.meetingPoint,
    if (proposedCategory != null) ItineraryField.category,
  ];

  bool get hasChanges => changedFields.isNotEmpty;

  /// [item] with this request's proposed values applied.
  ItineraryItem applyTo(ItineraryItem item) => item.copyWith(
    title: proposedTitle,
    time: proposedTime,
    meetingPoint: proposedMeetingPoint,
    category: proposedCategory,
  );
}
