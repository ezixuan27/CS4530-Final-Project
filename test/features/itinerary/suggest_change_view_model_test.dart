import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/features/itinerary/data/in_memory_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/itinerary_repository.dart';
import 'package:final_project/features/itinerary/view_models/suggest_change_view_model.dart';
import 'package:final_project/models/change_request.dart';
import 'package:final_project/models/itinerary_category.dart';

void main() {
  final me = AuthService.testUser.id; // 'u1'
  final nineAm = DateTime(2027, 4, 10, 9);

  late InMemoryTripRepository trips;
  late InMemoryItineraryRepository itinerary;
  final vms = <SuggestChangeViewModel>[];

  setUp(() {
    trips = InMemoryTripRepository();
    itinerary = InMemoryItineraryRepository();
  });

  tearDown(() {
    for (final vm in vms) {
      vm.dispose();
    }
    vms.clear();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// A trip on Apr 10–12 2027 with "Colosseum, 9 AM, South gate".
  /// Returns the trip id and item id.
  Future<(String, String)> seed({String organizerId = 'u9'}) async {
    final trip = await trips.createTrip(
      name: 'Rome',
      destination: 'Rome',
      startDate: DateTime(2027, 4, 10),
      endDate: DateTime(2027, 4, 12),
      organizerId: organizerId,
    );
    if (organizerId != me) await trips.joinTrip(trip.inviteCode, me);
    await itinerary.addItem(
      tripId: trip.id,
      title: 'Colosseum',
      time: nineAm,
      meetingPoint: 'South gate',
      category: ItineraryCategory.sightseeing,
    );
    final item = (await itinerary.watchItems(trip.id).first).single;
    return (trip.id, item.id);
  }

  Future<SuggestChangeViewModel> open(String tripId, String itemId) async {
    final vm = SuggestChangeViewModel(
      repository: itinerary,
      trips: trips,
      auth: InMemoryAuthService(),
      tripId: tripId,
      itemId: itemId,
    );
    vms.add(vm);
    await settle();
    return vm;
  }

  /// Submits the Colosseum with only [meetingPoint] changed.
  Future<String?> suggestPlace(
    SuggestChangeViewModel vm,
    String meetingPoint,
  ) => vm.submit(
    title: 'Colosseum',
    time: nineAm,
    meetingPoint: meetingPoint,
    category: ItineraryCategory.sightseeing,
  );

  Future<List<ChangeRequest>> requests(String tripId) =>
      itinerary.watchChangeRequests(tripId).first;

  test(
    'submit sends only the changed field: South gate -> North gate',
    () async {
      final (tripId, itemId) = await seed();
      final vm = await open(tripId, itemId);

      final error = await suggestPlace(vm, 'North gate');

      expect(error, isNull);
      final request = (await requests(tripId)).single;
      expect(request.changedFields, [ItineraryField.meetingPoint]);
      expect(request.proposedMeetingPoint, 'North gate');
      expect(request.proposedBy, me);
      expect(request.proposedByName, AuthService.testUser.name);
    },
  );

  test('submit with nothing changed asks for a change', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);

    final error = await suggestPlace(vm, '  South gate  ');

    expect(error, 'Change at least one field.');
    expect(await requests(tripId), isEmpty);
  });

  test('submit rejects a blank title', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);

    final error = await vm.submit(
      title: ' ',
      time: nineAm,
      meetingPoint: 'North gate',
      category: ItineraryCategory.sightseeing,
    );

    expect(error, 'Enter a title.');
    expect(await requests(tripId), isEmpty);
  });

  test('submitting again updates my pending suggestion', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);
    await suggestPlace(vm, 'North gate');
    await settle();

    final error = await suggestPlace(vm, 'East gate');

    expect(error, isNull);
    final request = (await requests(tripId)).single;
    expect(request.proposedMeetingPoint, 'East gate');
  });

  test('a double tap on Submit sends one suggestion', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);

    final results = await Future.wait([
      suggestPlace(vm, 'North gate'),
      suggestPlace(vm, 'North gate'),
    ]);

    expect(results, [null, 'Already saving.']);
    expect(await requests(tripId), hasLength(1));
  });

  test('the form starts from my pending suggestion', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);
    await suggestPlace(vm, 'North gate');

    await settle();

    expect(vm.myPending, isNotNull);
    expect(vm.draft!.meetingPoint, 'North gate');
    expect(vm.draft!.title, 'Colosseum');
  });

  test('withdraw removes my pending suggestion', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);
    await suggestPlace(vm, 'North gate');
    await settle();

    final error = await vm.withdraw();
    await settle();

    expect(error, isNull);
    expect(vm.myPending, isNull);
    expect(await requests(tripId), isEmpty);
  });

  test('history shows only my decided suggestions for this item', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);
    await suggestPlace(vm, 'North gate');
    final mine = (await requests(tripId)).single;
    await itinerary.declineChange(tripId: tripId, requestId: mine.id);
    await itinerary.suggestChange(
      tripId: tripId,
      itemId: itemId,
      proposedBy: 'u3',
      proposedByName: 'Cleo',
      proposal: const ChangeProposal(title: 'Tour'),
    );

    await settle();

    expect(vm.myPending, isNull);
    expect(vm.myHistory.single.status, ChangeStatus.declined);
  });

  test('the organizer cannot suggest a change', () async {
    final (tripId, itemId) = await seed(organizerId: me);
    final vm = await open(tripId, itemId);

    final error = await suggestPlace(vm, 'North gate');

    expect(vm.isOrganizer, isTrue);
    expect(error, 'Organizers can edit the item directly.');
    expect(await requests(tripId), isEmpty);
  });

  test('a deleted item cannot get a suggestion', () async {
    final (tripId, itemId) = await seed();
    final vm = await open(tripId, itemId);
    await itinerary.deleteItem(tripId: tripId, itemId: itemId);
    await settle();

    final error = await suggestPlace(vm, 'North gate');

    expect(vm.item, isNull);
    expect(error, 'This item was deleted.');
  });
}
