import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/models/trip.dart';

void main() {
  Trip makeTrip() => Trip(
    id: 'trip1',
    name: 'Italy Getaway',
    destination: 'Rome',
    startDate: DateTime(2027, 4, 10),
    endDate: DateTime(2027, 4, 18),
    inviteCode: 'RME27A',
    organizerId: 'ana',
    memberIds: const ['ana', 'ben'],
  );

  group('Trip.roleOf', () {
    test('returns organizer for the user who created the trip', () {
      // Arrange
      final trip = makeTrip();

      // Act
      final role = trip.roleOf('ana');

      // Assert
      expect(role, TripRole.organizer);
    });

    test('returns member for a user who joined with the code', () {
      // Arrange
      final trip = makeTrip();

      // Act
      final role = trip.roleOf('ben');

      // Assert
      expect(role, TripRole.member);
    });

    test('returns null for a user who is not in the trip', () {
      // Arrange
      final trip = makeTrip();

      // Act
      final role = trip.roleOf('stranger');

      // Assert
      expect(role, isNull);
    });
  });

  test('copyWith with new memberIds keeps every other field the same', () {
    // Arrange
    final trip = makeTrip();

    // Act
    final updated = trip.copyWith(memberIds: ['ana', 'ben', 'cleo']);

    // Assert
    expect(updated.memberIds, ['ana', 'ben', 'cleo']);
    expect(updated.id, trip.id);
    expect(updated.name, trip.name);
    expect(updated.destination, trip.destination);
    expect(updated.startDate, trip.startDate);
    expect(updated.endDate, trip.endDate);
    expect(updated.inviteCode, trip.inviteCode);
    expect(updated.organizerId, trip.organizerId);
  });
}
