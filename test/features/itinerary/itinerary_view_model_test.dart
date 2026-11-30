import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/features/itinerary/data/in_memory_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/itinerary_repository.dart';
import 'package:final_project/features/itinerary/view_models/itinerary_view_model.dart';
import 'package:final_project/models/itinerary_category.dart';
import 'package:final_project/models/itinerary_item.dart';

void main() {
  final me = AuthService.testUser.id; // 'u1'
  final beforeTrip = DateTime(2026, 11, 30);
  final day1 = DateTime(2027, 4, 10);
  final day2 = DateTime(2027, 4, 11);
  final day3 = DateTime(2027, 4, 12);

  late InMemoryTripRepository trips;
  late InMemoryItineraryRepository itinerary;
  final vms = <ItineraryViewModel>[];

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

  /// A 3-day trip, Apr 10–12 2027, that I'm in.
  Future<String> seedTrip({required String organizerId}) async {
    final trip = await trips.createTrip(
      name: 'Rome',
      destination: 'Rome',
      startDate: day1,
      endDate: day3,
      organizerId: organizerId,
    );
    if (organizerId != me) await trips.joinTrip(trip.inviteCode, me);
    return trip.id;
  }

  Future<ItineraryViewModel> open(String tripId, {DateTime? now}) async {
    final vm = ItineraryViewModel(
      repository: itinerary,
      trips: trips,
      auth: InMemoryAuthService(),
      tripId: tripId,
      now: now ?? beforeTrip,
    );
    vms.add(vm);
    await settle();
    return vm;
  }

  Future<void> addItem(String tripId, String title, DateTime time) =>
      itinerary.addItem(
        tripId: tripId,
        title: title,
        time: time,
        meetingPoint: 'Hotel',
        category: ItineraryCategory.other,
      );

  test('isOrganizer is true only for the trip organizer', () async {
    final mine = await seedTrip(organizerId: me);
    final theirs = await seedTrip(organizerId: 'u9');

    final organizerVm = await open(mine);
    final memberVm = await open(theirs);

    expect(organizerVm.isOrganizer, isTrue);
    expect(memberVm.isOrganizer, isFalse);
  });

  test(
    'days cover every trip day and start on Day 1 before the trip',
    () async {
      final tripId = await seedTrip(organizerId: me);

      final vm = await open(tripId, now: beforeTrip);

      expect(vm.days, [day1, day2, day3]);
      expect(vm.selectedDay, day1);
      expect(vm.dayLabel(day2), 'Day 2 · Apr 11');
    },
  );

  test('starts on today when today is a trip day', () async {
    final tripId = await seedTrip(organizerId: me);

    final vm = await open(tripId, now: DateTime(2027, 4, 11, 15));

    expect(vm.selectedDay, day2);
  });

  test('items before the trip share one Before tab at the front', () async {
    final tripId = await seedTrip(organizerId: me);
    await addItem(tripId, 'Planning call', DateTime(2027, 4, 1, 20));
    await addItem(tripId, 'Meet at airport', DateTime(2027, 4, 9, 18));

    final vm = await open(tripId);

    final before = vm.days.first;
    expect(vm.days, hasLength(4));
    expect(vm.dayLabel(before), 'Before');
    expect(vm.itemsFor(before).map((i) => i.title), [
      'Planning call',
      'Meet at airport',
    ]);
  });

  test("itemsFor returns only that day's items, earliest first", () async {
    final tripId = await seedTrip(organizerId: me);
    await addItem(tripId, 'Lunch', DateTime(2027, 4, 10, 12));
    await addItem(tripId, 'Colosseum', DateTime(2027, 4, 10, 9));
    await addItem(tripId, 'Vatican', DateTime(2027, 4, 11, 9));

    final vm = await open(tripId);

    expect(vm.itemsFor(day1).map((i) => i.title), ['Colosseum', 'Lunch']);
  });

  test('addItem saves the item and shows its day', () async {
    final vm = await open(await seedTrip(organizerId: me));

    final error = await vm.addItem(
      title: '  Vatican  ',
      time: DateTime(2027, 4, 11, 9),
      meetingPoint: 'Main entrance',
      category: ItineraryCategory.sightseeing,
    );
    await settle();

    expect(error, isNull);
    expect(vm.selectedDay, day2);
    final item = vm.itemsFor(day2).single;
    expect(item.title, 'Vatican');
    expect(item.meetingPoint, 'Main entrance');
    expect(item.category, ItineraryCategory.sightseeing);
  });

  test('addItem rejects blank fields and dates far from the trip', () async {
    final vm = await open(await seedTrip(organizerId: me));
    Future<String?> add(String title, String meetingPoint, DateTime time) =>
        vm.addItem(
          title: title,
          time: time,
          meetingPoint: meetingPoint,
          category: ItineraryCategory.other,
        );

    final blankTitle = await add(' ', 'Hotel', day1);
    final blankPlace = await add('Lunch', ' ', day1);
    final tooEarly = await add('Lunch', 'Hotel', DateTime(2027, 3, 1));

    expect(blankTitle, 'Enter a title.');
    expect(blankPlace, 'Enter a meeting point.');
    expect(tooEarly, 'Pick a date within 30 days of the trip.');
    expect(await itinerary.watchItems(vm.tripId).first, isEmpty);
  });

  test('a member cannot add, edit, or delete items', () async {
    final tripId = await seedTrip(organizerId: 'u9');
    await addItem(tripId, 'Colosseum', DateTime(2027, 4, 10, 9));
    final vm = await open(tripId);
    final item = vm.itemsFor(day1).single;

    final addError = await vm.addItem(
      title: 'Lunch',
      time: day1,
      meetingPoint: 'Hotel',
      category: ItineraryCategory.food,
    );
    final editError = await vm.editItem(
      item,
      title: 'Tour',
      time: item.time,
      meetingPoint: 'North gate',
      category: ItineraryCategory.activity,
    );
    final deleteError = await vm.deleteItem(item);

    expect(addError, 'Only the organizer can add items.');
    expect(editError, 'Only the organizer can edit items.');
    expect(deleteError, 'Only the organizer can delete items.');
    expect(vm.itemsFor(day1).single.title, 'Colosseum');
  });

  test('editItem changes the item and moves to its new day', () async {
    final tripId = await seedTrip(organizerId: me);
    await addItem(tripId, 'Colosseum', DateTime(2027, 4, 10, 9));
    final vm = await open(tripId);
    final item = vm.itemsFor(day1).single;

    final error = await vm.editItem(
      item,
      title: 'Colosseum tour',
      time: DateTime(2027, 4, 12, 14),
      meetingPoint: 'North gate',
      category: ItineraryCategory.activity,
    );
    await settle();

    expect(error, isNull);
    expect(vm.selectedDay, day3);
    expect(vm.itemsFor(day1), isEmpty);
    expect(vm.itemsFor(day3).single.meetingPoint, 'North gate');
  });

  test('deleteItem removes the item', () async {
    final tripId = await seedTrip(organizerId: me);
    await addItem(tripId, 'Colosseum', DateTime(2027, 4, 10, 9));
    final vm = await open(tripId);

    final error = await vm.deleteItem(vm.itemsFor(day1).single);
    await settle();

    expect(error, isNull);
    expect(vm.itemsFor(day1), isEmpty);
  });

  test('pending counts and my pending flag follow the suggestions', () async {
    final tripId = await seedTrip(organizerId: 'u9');
    await addItem(tripId, 'Colosseum', DateTime(2027, 4, 10, 9));
    await addItem(tripId, 'Lunch', DateTime(2027, 4, 10, 12));
    final items = await itinerary.watchItems(tripId).first;
    Future<void> suggest(String itemId, String by) => itinerary.suggestChange(
      tripId: tripId,
      itemId: itemId,
      proposedBy: by,
      proposedByName: by,
      proposal: const ChangeProposal(meetingPoint: 'North gate'),
    );
    await suggest(items[0].id, me);
    await suggest(items[0].id, 'u3');

    final vm = await open(tripId);

    expect(vm.pendingCount, 2);
    expect(vm.pendingCountFor(items[0].id), 2);
    expect(vm.hasMyPending(items[0].id), isTrue);
    expect(vm.hasMyPending(items[1].id), isFalse);
  });

  test('a double tap on Save adds the item only once', () async {
    final vm = await open(await seedTrip(organizerId: me));
    Future<String?> tapSave() => vm.addItem(
      title: 'Lunch',
      time: DateTime(2027, 4, 10, 12),
      meetingPoint: 'Roscioli',
      category: ItineraryCategory.food,
    );

    final results = await Future.wait([tapSave(), tapSave()]);
    await settle();

    expect(results, [null, 'Already saving.']);
    expect(vm.itemsFor(day1), hasLength(1));
  });

  test('a stream error stops the spinner and shows a message', () async {
    final tripId = await seedTrip(organizerId: me);

    final vm = ItineraryViewModel(
      repository: _FailingItineraryRepository(),
      trips: trips,
      auth: InMemoryAuthService(),
      tripId: tripId,
      now: beforeTrip,
    );
    vms.add(vm);
    await settle();

    expect(vm.isLoading, isFalse);
    expect(vm.loadError, 'Could not load the itinerary. Try again later.');
  });

  test('formatTime and formatDay', () {
    expect(ItineraryViewModel.formatTime(DateTime(2027, 4, 10, 9)), '9:00 AM');
    expect(
      ItineraryViewModel.formatTime(DateTime(2027, 4, 10, 12, 30)),
      '12:30 PM',
    );
    expect(
      ItineraryViewModel.formatTime(DateTime(2027, 4, 10, 0, 5)),
      '12:05 AM',
    );
    expect(ItineraryViewModel.formatDay(day1), 'Sat, Apr 10');
  });
}

/// Fails like Firestore does once test mode expires (permission-denied).
class _FailingItineraryRepository extends InMemoryItineraryRepository {
  @override
  Stream<List<ItineraryItem>> watchItems(String tripId) =>
      Stream.error(Exception('permission-denied'));
}
