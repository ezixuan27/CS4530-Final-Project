import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/features/itinerary/data/in_memory_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/itinerary_repository.dart';
import 'package:final_project/features/itinerary/view_models/review_suggestions_view_model.dart';
import 'package:final_project/models/change_request.dart';
import 'package:final_project/models/itinerary_category.dart';
import 'package:final_project/models/itinerary_item.dart';

void main() {
  final me = AuthService.testUser.id; // 'u1'

  late InMemoryTripRepository trips;
  late InMemoryItineraryRepository itinerary;
  final vms = <ReviewSuggestionsViewModel>[];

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

  /// A trip on Apr 10–12 2027 that I organize, with the given items.
  Future<String> seedTrip({
    String organizerId = 'u1',
    List<(String, int)> items = const [('Colosseum', 9)],
  }) async {
    final trip = await trips.createTrip(
      name: 'Rome',
      destination: 'Rome',
      startDate: DateTime(2027, 4, 10),
      endDate: DateTime(2027, 4, 12),
      organizerId: organizerId,
    );
    if (organizerId != me) await trips.joinTrip(trip.inviteCode, me);
    for (final (title, hour) in items) {
      await itinerary.addItem(
        tripId: trip.id,
        title: title,
        time: DateTime(2027, 4, 10, hour),
        meetingPoint: 'South gate',
        category: ItineraryCategory.sightseeing,
      );
    }
    return trip.id;
  }

  Future<ItineraryItem> itemNamed(String tripId, String title) async =>
      (await itinerary.watchItems(tripId).first).firstWhere(
        (i) => i.title == title,
      );

  Future<void> suggest(
    String tripId,
    String itemId,
    ChangeProposal proposal, {
    String by = 'u2',
    String name = 'Ben',
  }) => itinerary.suggestChange(
    tripId: tripId,
    itemId: itemId,
    proposedBy: by,
    proposedByName: name,
    proposal: proposal,
  );

  Future<ReviewSuggestionsViewModel> open(String tripId) async {
    final vm = ReviewSuggestionsViewModel(
      repository: itinerary,
      trips: trips,
      auth: InMemoryAuthService(),
      tripId: tripId,
    );
    vms.add(vm);
    await settle();
    return vm;
  }

  test('approve applies the change: South gate -> North gate', () async {
    final tripId = await seedTrip();
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    final vm = await open(tripId);
    final request = vm.pendingGroups.single.requests.single;

    final error = await vm.approve(request);
    await settle();

    expect(error, isNull);
    expect(vm.itemFor(colosseum.id)!.meetingPoint, 'North gate');
    expect(vm.pendingGroups, isEmpty);
    expect(vm.history.single.status, ChangeStatus.approved);
  });

  test('decline keeps the item and marks the suggestion declined', () async {
    final tripId = await seedTrip();
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    final vm = await open(tripId);

    final error = await vm.decline(vm.pendingGroups.single.requests.single);
    await settle();

    expect(error, isNull);
    expect(vm.itemFor(colosseum.id)!.meetingPoint, 'South gate');
    expect(vm.history.single.status, ChangeStatus.declined);
  });

  test('pending suggestions are grouped by item in itinerary order', () async {
    final tripId = await seedTrip(items: [('Lunch', 12), ('Colosseum', 9)]);
    final lunch = await itemNamed(tripId, 'Lunch');
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(tripId, lunch.id, const ChangeProposal(title: 'Pizza'));
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(title: 'Tour'),
      by: 'u2',
    );
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
      by: 'u3',
      name: 'Cleo',
    );

    final vm = await open(tripId);

    final groups = vm.pendingGroups;
    expect(groups.map((g) => g.item!.title), ['Colosseum', 'Lunch']);
    expect(groups.first.requests.map((r) => r.proposedByName), ['Ben', 'Cleo']);
    expect(vm.pendingCount, 3);
  });

  test('after approving one, the other shows what its member saw', () async {
    final tripId = await seedTrip();
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'East gate'),
      by: 'u3',
      name: 'Cleo',
    );
    final vm = await open(tripId);
    final [ben, cleo] = vm.pendingGroups.single.requests;

    await vm.approve(ben);
    await settle();

    final change = vm.changesFor(cleo).single;
    expect(change.current, 'North gate');
    expect(change.proposed, 'East gate');
    expect(change.saw, 'South gate');
    expect(change.alreadyMatches, isFalse);
  });

  test('a suggestion the item already matches says so', () async {
    final tripId = await seedTrip();
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    await itinerary.updateItem(
      tripId: tripId,
      itemId: colosseum.id,
      title: colosseum.title,
      time: colosseum.time,
      meetingPoint: 'North gate',
      category: colosseum.category,
    );

    final vm = await open(tripId);

    final change = vm
        .changesFor(vm.pendingGroups.single.requests.single)
        .single;
    expect(change.alreadyMatches, isTrue);
  });

  test('a member cannot approve or decline', () async {
    final tripId = await seedTrip(organizerId: 'u9');
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    final vm = await open(tripId);
    final request = vm.pendingGroups.single.requests.single;

    final approveError = await vm.approve(request);
    final declineError = await vm.decline(request);

    expect(vm.isOrganizer, isFalse);
    expect(approveError, 'Only the organizer can review suggestions.');
    expect(declineError, 'Only the organizer can review suggestions.');
    expect(vm.pendingCount, 1);
  });

  test('a double tap on Approve approves once', () async {
    final tripId = await seedTrip();
    final colosseum = await itemNamed(tripId, 'Colosseum');
    await suggest(
      tripId,
      colosseum.id,
      const ChangeProposal(meetingPoint: 'North gate'),
    );
    final vm = await open(tripId);
    final request = vm.pendingGroups.single.requests.single;

    final results = await Future.wait([
      vm.approve(request),
      vm.approve(request),
    ]);

    expect(results, [null, 'Already saving.']);
  });
}
