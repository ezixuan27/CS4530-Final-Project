import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/features/trips/view_models/trip_overview_view_model.dart';
import 'package:final_project/models/trip.dart';

void main() {
  final me = AuthService.testUser.id;
  late InMemoryTripRepository repo;

  setUp(() => repo = InMemoryTripRepository());

  Future<Trip> makeTrip(String organizerId) => repo.createTrip(
    name: 'Italy Getaway',
    destination: 'Rome',
    startDate: DateTime(2027, 4, 10),
    endDate: DateTime(2027, 4, 18),
    organizerId: organizerId,
  );

  TripOverviewViewModel openOverview(String tripId) => TripOverviewViewModel(
    repository: repo,
    auth: InMemoryAuthService(),
    tripId: tripId,
  );

  // lets the trip stream deliver its value
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('is loading until the trip arrives from the repository', () async {
    // Arrange
    final trip = await makeTrip(me);

    // Act
    final vm = openOverview(trip.id);
    final loadingAtStart = vm.isLoading;
    await settle();

    // Assert
    expect(loadingAtStart, isTrue);
    expect(vm.isLoading, isFalse);
    expect(vm.trip?.name, 'Italy Getaway');
    vm.dispose();
  });

  test('organizer of the trip gets isOrganizer true', () async {
    // Arrange
    final trip = await makeTrip(me);

    // Act
    final vm = openOverview(trip.id);
    await settle();

    // Assert
    expect(vm.isOrganizer, isTrue);
    vm.dispose();
  });

  test('member who joined sees the trip but is not the organizer', () async {
    // Arrange
    final trip = await makeTrip('friend');
    await repo.joinTrip(trip.inviteCode, me);

    // Act
    final vm = openOverview(trip.id);
    await settle();

    // Assert
    expect(vm.trip, isNotNull);
    expect(vm.isOrganizer, isFalse);
    vm.dispose();
  });

  test('trip is hidden from a user who is not in it', () async {
    // Arrange
    final trip = await makeTrip('friend');

    // Act
    final vm = openOverview(trip.id);
    await settle();

    // Assert
    expect(vm.isLoading, isFalse);
    expect(vm.trip, isNull);
    expect(vm.isOrganizer, isFalse);
    vm.dispose();
  });

  test('unknown trip id finishes loading with no trip', () async {
    // Arrange
    const unknownId = 'does-not-exist';

    // Act
    final vm = openOverview(unknownId);
    await settle();

    // Assert
    expect(vm.isLoading, isFalse);
    expect(vm.trip, isNull);
    vm.dispose();
  });

  test('dates shows the start and end date in a readable format', () async {
    // Arrange
    final trip = await makeTrip(me);
    final vm = openOverview(trip.id);
    await settle();

    // Act
    final dates = vm.dates;

    // Assert
    expect(dates, 'Apr 10, 2027 – Apr 18, 2027');
    vm.dispose();
  });

  test('member list updates live when someone joins', () async {
    // Arrange
    final trip = await makeTrip(me);
    final vm = openOverview(trip.id);
    await settle();
    var notified = 0;
    vm.addListener(() => notified++);

    // Act
    await repo.joinTrip(trip.inviteCode, 'friend');
    await settle();

    // Assert
    expect(vm.trip!.memberIds, [me, 'friend']);
    expect(notified, greaterThan(0));
    vm.dispose();
  });

  test('after dispose, a new join does not crash the view model', () async {
    // Arrange
    final trip = await makeTrip(me);
    final vm = openOverview(trip.id);
    await settle();

    // Act
    vm.dispose();
    await repo.joinTrip(trip.inviteCode, 'friend');
    await settle();

    // Assert
    // a disposed ChangeNotifier throws if notified, so getting here means
    // the stream was cancelled
    expect(await repo.tripById(trip.id), isNotNull);
  });
}
