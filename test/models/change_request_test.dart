import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/models/change_request.dart';
import 'package:final_project/models/itinerary_category.dart';
import 'package:final_project/models/itinerary_item.dart';

void main() {
  final item = ItineraryItem(
    id: 'item1',
    tripId: 'trip1',
    title: 'Colosseum',
    time: DateTime(2027, 4, 10, 9),
    meetingPoint: 'South gate',
    category: ItineraryCategory.sightseeing,
  );

  ChangeRequest request({
    String? title,
    DateTime? time,
    String? meetingPoint,
    ItineraryCategory? category,
  }) => ChangeRequest(
    id: 'req1',
    tripId: 'trip1',
    itemId: 'item1',
    proposedBy: 'u2',
    proposedByName: 'Ben',
    createdAt: DateTime(2027, 4, 1),
    updatedAt: DateTime(2027, 4, 1),
    originalTitle: item.title,
    originalTime: item.time,
    originalMeetingPoint: item.meetingPoint,
    originalCategory: item.category,
    proposedTitle: title,
    proposedTime: time,
    proposedMeetingPoint: meetingPoint,
    proposedCategory: category,
  );

  group('ItineraryCategory.fromName', () {
    test('returns the matching category', () {
      expect(ItineraryCategory.fromName('food'), ItineraryCategory.food);
    });

    test('falls back to other for unknown or missing values', () {
      expect(ItineraryCategory.fromName('museum'), ItineraryCategory.other);
      expect(ItineraryCategory.fromName(null), ItineraryCategory.other);
    });
  });

  group('ItineraryItem', () {
    test('category defaults to other', () {
      final plain = ItineraryItem(
        id: 'i',
        tripId: 't',
        title: 'Lunch',
        time: DateTime(2027, 4, 10, 12),
        meetingPoint: 'Hotel lobby',
      );
      expect(plain.category, ItineraryCategory.other);
    });

    test('copyWith keeps fields that are not given', () {
      final moved = item.copyWith(meetingPoint: 'North gate');
      expect(moved.meetingPoint, 'North gate');
      expect(moved.id, 'item1');
      expect(moved.title, 'Colosseum');
      expect(moved.time, item.time);
      expect(moved.category, ItineraryCategory.sightseeing);
    });
  });

  group('ChangeRequest', () {
    test('a new request is pending', () {
      expect(request(meetingPoint: 'North gate').isPending, isTrue);
    });

    test('changedFields lists only the proposed fields, in display order', () {
      final r = request(
        category: ItineraryCategory.activity,
        meetingPoint: 'North gate',
        time: DateTime(2027, 4, 10, 10),
      );
      expect(r.changedFields, [
        ItineraryField.time,
        ItineraryField.meetingPoint,
        ItineraryField.category,
      ]);
    });

    test('hasChanges is false when nothing is proposed', () {
      expect(request().hasChanges, isFalse);
      expect(request(title: 'Colosseum tour').hasChanges, isTrue);
    });

    test('applyTo changes only the proposed fields', () {
      final updated = request(meetingPoint: 'North gate').applyTo(item);
      expect(updated.meetingPoint, 'North gate');
      expect(updated.title, 'Colosseum');
      expect(updated.time, item.time);
      expect(updated.category, ItineraryCategory.sightseeing);
    });

    test('applyTo can change every field at once', () {
      final newTime = DateTime(2027, 4, 11, 14);
      final updated = request(
        title: 'Colosseum tour',
        time: newTime,
        meetingPoint: 'North gate',
        category: ItineraryCategory.activity,
      ).applyTo(item);
      expect(updated.title, 'Colosseum tour');
      expect(updated.time, newTime);
      expect(updated.meetingPoint, 'North gate');
      expect(updated.category, ItineraryCategory.activity);
    });
  });
}
