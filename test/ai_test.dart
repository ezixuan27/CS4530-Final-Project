import 'dart:async';

import 'package:final_project/data/in_memory_auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/data/trip_repository.dart';
import 'package:final_project/features/trips/view_models/join_trip_view_model.dart';
import 'package:final_project/features/trips/view_models/trip_overview_view_model.dart';
import 'package:final_project/models/trip.dart';
import 'package:flutter_test/flutter_test.dart';

Trip makeTrip() => Trip(
  id: 't1',
  name: 'Spring Break',
  destination: 'Lisbon',
  startDate: DateTime(2027, 4, 10),
  endDate: DateTime(2027, 4, 18),
  inviteCode: 'RME27A',
  organizerId: 'org',
  memberIds: const ['org', 'm1'],
);

Future<Trip> createTrip(
  InMemoryTripRepository repo, {
  String organizerId = 'u1',
}) => repo.createTrip(
  name: 'Spring Break',
  destination: 'Lisbon',
  startDate: DateTime(2027, 4, 10),
  endDate: DateTime(2027, 4, 18),
  organizerId: organizerId,
);

// signed in as u1, disposed after each test
TripOverviewViewModel makeVm(TripRepository repo, String tripId) {
  final vm = TripOverviewViewModel(
    repository: repo,
    auth: InMemoryAuthService(),
    tripId: tripId,
  );
  addTearDown(vm.dispose);
  return vm;
}

// lets the test push trips or errors into watchTrip by hand
class _ControlledTripRepository extends InMemoryTripRepository {
  final controller = StreamController<Trip?>();

  @override
  Stream<Trip?> watchTrip(String id) => controller.stream;
}

// joinTrip waits until the test opens the gate, like a slow network
class _SlowTripRepository extends InMemoryTripRepository {
  final gate = Completer<void>();

  @override
  Future<Trip?> joinTrip(String inviteCode, String userId) async {
    await gate.future;
    return super.joinTrip(inviteCode, userId);
  }
}

void main() {
  test(
    'roleOf gives organizer, member, or null for someone not in the trip',
    () {
      // Arrange
      final trip = makeTrip();

      // Act
      final organizer = trip.roleOf('org');
      final member = trip.roleOf('m1');
      final outsider = trip.roleOf('stranger');

      // Assert
      expect(organizer, TripRole.organizer);
      expect(member, TripRole.member);
      expect(outsider, isNull);
    },
  );

  test('copyWith replaces memberIds and keeps every other field', () {
    // Arrange
    final trip = makeTrip();

    // Act
    final copy = trip.copyWith(memberIds: ['org', 'm1', 'm2']);

    // Assert
    expect(copy.memberIds, ['org', 'm1', 'm2']);
    expect(copy.id, trip.id);
    expect(copy.name, trip.name);
    expect(copy.destination, trip.destination);
    expect(copy.startDate, trip.startDate);
    expect(copy.endDate, trip.endDate);
    expect(copy.inviteCode, trip.inviteCode);
    expect(copy.organizerId, trip.organizerId);
  });

  test('a member who joined with the invite code sees the trip but is not organizer', () async {
    // Arrange
    final repo = InMemoryTripRepository();
    final trip = await createTrip(repo, organizerId: 'someone');
    await repo.joinTrip(trip.inviteCode, 'u1');

    // Act
    final vm = makeVm(repo, trip.id);
    await pumpEventQueue();

    // Assert
    expect(vm.isLoading, isFalse);
    expect(vm.trip, isNotNull);
    expect(vm.isOrganizer, isFalse);
  });

  test('trip is hidden from a user who is not in it', () async {
    // Arrange
    final repo = InMemoryTripRepository();
    final trip = await createTrip(repo, organizerId: 'someone');

    // Act
    final vm = makeVm(repo, trip.id);
    await pumpEventQueue();

    // Assert
    expect(vm.isLoading, isFalse);
    expect(vm.trip, isNull);
    expect(vm.isOrganizer, isFalse);
  });

  test('member list updates live when someone joins', () async {
    // Arrange
    final repo = InMemoryTripRepository();
    final trip = await createTrip(repo);
    final vm = makeVm(repo, trip.id);
    await pumpEventQueue();
    var notified = 0;
    vm.addListener(() => notified++);

    // Act
    await repo.joinTrip(trip.inviteCode, 'u2');
    await pumpEventQueue();

    // Assert
    expect(vm.trip!.memberIds, ['u1', 'u2']);
    expect(notified, greaterThan(0));
  });

  test('error before the first trip ends loading and sets loadError', () async {
    // Arrange
    final repo = _ControlledTripRepository();
    final vm = makeVm(repo, 'trip1');

    // Act
    repo.controller.addError(Exception('permission-denied'));
    await pumpEventQueue();

    // Assert
    expect(vm.isLoading, isFalse);
    expect(vm.loadError, 'Could not load this trip. Try again later.');
    expect(vm.trip, isNull);
  });

  test('isJoining is true while the join is running and false after', () async {
    // Arrange
    final repo = _SlowTripRepository();
    final trip = await repo.createTrip(
      name: 'Lisbon Weekend',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 1),
      endDate: DateTime(2027, 5, 3),
      organizerId: 'friend',
    );
    final vm = JoinTripViewModel(repository: repo, auth: InMemoryAuthService());
    addTearDown(vm.dispose);

    // Act
    final joining = vm.join(trip.inviteCode);
    final busyWhileWaiting = vm.isJoining;
    repo.gate.complete();
    final joined = await joining;

    // Assert
    expect(busyWhileWaiting, isTrue);
    expect(vm.isJoining, isFalse);
    expect(joined?.id, trip.id);
  });
}
