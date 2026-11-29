import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/data/firestore_trip_repository.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/data/trip_repository.dart';
import 'package:final_project/models/trip.dart';

/// Same tests on both versions so they act the same.
void main() {
  final implementations = <String, TripRepository Function()>{
    'InMemoryTripRepository': InMemoryTripRepository.new,
    'FirestoreTripRepository': () =>
        FirestoreTripRepository(firestore: FakeFirebaseFirestore()),
  };

  implementations.forEach((name, create) {
    group(name, () {
      late TripRepository repo;
      setUp(() => repo = create());

      Future<Trip> createItaly({String organizerId = 'u1'}) => repo.createTrip(
        name: 'Italy Getaway',
        destination: 'Rome',
        startDate: DateTime(2027, 4, 10),
        endDate: DateTime(2027, 4, 18),
        organizerId: organizerId,
      );

      test('createTrip saves the trip with the creator as organizer', () async {
        final trip = await createItaly();
        final saved = await repo.tripById(trip.id);

        expect(saved, isNotNull);
        expect(saved!.name, 'Italy Getaway');
        expect(saved.destination, 'Rome');
        expect(saved.startDate, DateTime(2027, 4, 10));
        expect(saved.endDate, DateTime(2027, 4, 18));
        expect(saved.inviteCode, trip.inviteCode);
        expect(saved.memberIds, ['u1']);
        expect(saved.roleOf('u1'), TripRole.organizer);
      });

      test('invite code is 6 easy-to-read characters', () async {
        final trip = await createItaly();
        expect(trip.inviteCode, matches(RegExp(r'^[A-HJ-NP-Z2-9]{6}$')));
      });

      test('two trips get different codes', () async {
        final a = await createItaly();
        final b = await createItaly();
        expect(a.id, isNot(b.id));
        expect(a.inviteCode, isNot(b.inviteCode));
      });

      test('tripById returns null for an unknown id', () async {
        expect(await repo.tripById('nope'), isNull);
      });

      test('joinTrip adds the user as a member', () async {
        final trip = await createItaly();
        final joined = await repo.joinTrip(trip.inviteCode, 'u2');

        expect(joined?.id, trip.id);
        expect(joined!.roleOf('u2'), TripRole.member);
        expect((await repo.tripById(trip.id))!.memberIds, ['u1', 'u2']);
      });

      test('joinTrip ignores case and spaces', () async {
        final trip = await createItaly();
        final joined = await repo.joinTrip(
          '  ${trip.inviteCode.toLowerCase()} ',
          'u2',
        );
        expect(joined?.id, trip.id);
      });

      test('joining twice only adds you once', () async {
        final trip = await createItaly();
        await repo.joinTrip(trip.inviteCode, 'u2');
        final again = await repo.joinTrip(trip.inviteCode, 'u2');

        expect(again!.memberIds, ['u1', 'u2']);
        expect((await repo.tripById(trip.id))!.memberIds, ['u1', 'u2']);
      });

      test('organizer joining their own trip stays organizer', () async {
        final trip = await createItaly();
        final joined = await repo.joinTrip(trip.inviteCode, 'u1');

        expect(joined!.roleOf('u1'), TripRole.organizer);
        expect((await repo.tripById(trip.id))!.memberIds, ['u1']);
      });

      test('unknown code returns null and changes nothing', () async {
        final trip = await createItaly();
        expect(await repo.joinTrip('ZZZZZZ', 'u2'), isNull);
        expect((await repo.tripById(trip.id))!.memberIds, ['u1']);
      });

      test('tripsForUser only returns trips you are in', () async {
        final mine = await createItaly();
        final joined = await createItaly(organizerId: 'friend');
        await createItaly(organizerId: 'friend');
        await repo.joinTrip(joined.inviteCode, 'u1');

        final ids = (await repo.tripsForUser('u1')).map((t) => t.id);
        expect(ids, unorderedEquals([mine.id, joined.id]));
        expect(await repo.tripsForUser('nobody'), isEmpty);
      });

      test('watchTripsForUser updates when you join a trip', () async {
        final trip = await createItaly();
        final updates = expectLater(
          repo.watchTripsForUser('u2').map((trips) => trips.length),
          emitsInOrder([0, 1]),
        );
        await repo.joinTrip(trip.inviteCode, 'u2');
        await updates;
      });

      test('watchTrip updates when someone joins', () async {
        final trip = await createItaly();
        final updates = expectLater(
          // the fake db sends one null first even though the trip exists
          repo
              .watchTrip(trip.id)
              .where((t) => t != null)
              .map((t) => t!.memberIds.length),
          emitsInOrder([1, 2]),
        );
        await repo.joinTrip(trip.inviteCode, 'u2');
        await updates;
      });

      test('watchTrip emits null for an unknown id', () async {
        expect(await repo.watchTrip('nope').first, isNull);
      });
    });
  });

  // how it's stored in Firestore
  group('FirestoreTripRepository storage', () {
    late FakeFirebaseFirestore db;
    late FirestoreTripRepository repo;

    setUp(() {
      db = FakeFirebaseFirestore();
      repo = FirestoreTripRepository(firestore: db);
    });

    Future<Trip> createItaly() => repo.createTrip(
      name: 'Italy Getaway',
      destination: 'Rome',
      startDate: DateTime(2027, 4, 10),
      endDate: DateTime(2027, 4, 18),
      organizerId: 'u1',
    );

    test('createTrip writes the trip and its inviteCodes doc', () async {
      final trip = await createItaly();

      final code = await db
          .collection('inviteCodes')
          .doc(trip.inviteCode)
          .get();
      expect(code.data(), {'tripId': trip.id});

      final doc = (await db.collection('trips').doc(trip.id).get()).data()!;
      expect(doc['startDate'], isA<Timestamp>());
      expect(doc['endDate'], isA<Timestamp>());
      expect(doc['organizerId'], 'u1');
      expect(doc['memberIds'], ['u1']);
      expect(doc['inviteCode'], trip.inviteCode);
      expect(doc['createdAt'], isNotNull);
    });

    test(
      'codes with weird characters return null instead of crashing',
      () async {
        await createItaly();
        expect(await repo.joinTrip('AB/CD1', 'u2'), isNull);
        expect(await repo.joinTrip('', 'u2'), isNull);
      },
    );

    test('code pointing at a deleted trip returns null', () async {
      final trip = await createItaly();
      await db.collection('trips').doc(trip.id).delete();
      expect(await repo.joinTrip(trip.inviteCode, 'u2'), isNull);
    });

    test(
      'trip added by hand without an inviteCodes doc cannot be joined',
      () async {
        await db.collection('trips').doc('demo').set({
          'name': 'Demo Trip',
          'destination': 'London',
          'startDate': Timestamp.fromDate(DateTime(2026, 11, 1)),
          'endDate': Timestamp.fromDate(DateTime(2026, 11, 7)),
          'inviteCode': 'DEMODM',
          'organizerId': 'u1',
          'memberIds': ['u1'],
        });
        expect(await repo.joinTrip('DEMODM', 'u2'), isNull);

        // works once the inviteCodes doc is there
        await db.collection('inviteCodes').doc('DEMODM').set({
          'tripId': 'demo',
        });
        expect((await repo.joinTrip('DEMODM', 'u2'))?.id, 'demo');
      },
    );
  });
}
