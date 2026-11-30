import 'itinerary_category.dart';

/// One stop in a trip's plan, e.g. "Colosseum, 9 AM, North gate" (Story 5).
class ItineraryItem {
  final String id;
  final String tripId;
  final String title;
  final DateTime time;
  final String meetingPoint;
  final ItineraryCategory category;

  const ItineraryItem({
    required this.id,
    required this.tripId,
    required this.title,
    required this.time,
    required this.meetingPoint,
    this.category = ItineraryCategory.other,
  });

  ItineraryItem copyWith({
    String? title,
    DateTime? time,
    String? meetingPoint,
    ItineraryCategory? category,
  }) => ItineraryItem(
    id: id,
    tripId: tripId,
    title: title ?? this.title,
    time: time ?? this.time,
    meetingPoint: meetingPoint ?? this.meetingPoint,
    category: category ?? this.category,
  );
}
