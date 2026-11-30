import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/features/itinerary/data/firestore_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/in_memory_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/itinerary_repository.dart';
import 'package:final_project/models/change_request.dart';
import 'package:final_project/models/itinerary_category.dart';
import 'package:final_project/models/itinerary_item.dart';

/// Both implementations must behave the same, so the same tests run on each.
void main() {
  final implementations = <String, ItineraryRepository Function()>{
    'InMemoryItineraryRepository': InMemoryItineraryRepository.new,
    'FirestoreItineraryRepository': () =>
        FirestoreItineraryRepository(FakeFirebaseFirestore()),
  };

  final nineAm = DateTime(2027, 4, 10, 9);

  implementations.forEach((name, create) {
    group(name, () {
      late ItineraryRepository repo;
      setUp(() => repo = create());

      Future<List<ItineraryItem>> items([String tripId = 'trip1']) =>
          repo.watchItems(tripId).first;

      Future<List<ChangeRequest>> requests() =>
          repo.watchChangeRequests('trip1').first;

      /// Adds "Colosseum, 9 AM, South gate" and returns it.
      Future<ItineraryItem> addColosseum() async {
        await repo.addItem(
          tripId: 'trip1',
          title: 'Colosseum',
          time: nineAm,
          meetingPoint: 'South gate',
          category: ItineraryCategory.sightseeing,
        );
        return (await items()).single;
      }

      Future<void> suggest(
        String itemId,
        ChangeProposal proposal, {
        String by = 'u2',
        String byName = 'Ben',
      }) => repo.suggestChange(
        tripId: 'trip1',
        itemId: itemId,
        proposedBy: by,
        proposedByName: byName,
        proposal: proposal,
      );

      group('items', () {
        test('starts with an empty list', () async {
          expect(await items(), isEmpty);
        });

        test('added item is stored with all fields', () async {
          final item = await addColosseum();
          expect(item.id, isNotEmpty);
          expect(item.tripId, 'trip1');
          expect(item.title, 'Colosseum');
          expect(item.time, nineAm);
          expect(item.meetingPoint, 'South gate');
          expect(item.category, ItineraryCategory.sightseeing);
        });

        test('items are sorted by time and scoped to the trip', () async {
          for (final (trip, title, hour) in [
            ('trip1', 'Lunch', 12),
            ('trip1', 'Breakfast', 8),
            ('trip2', 'Other trip', 10),
          ]) {
            await repo.addItem(
              tripId: trip,
              title: title,
              time: DateTime(2027, 4, 10, hour),
              meetingPoint: 'Hotel',
              category: ItineraryCategory.food,
            );
          }
          expect((await items()).map((i) => i.title), ['Breakfast', 'Lunch']);
        });

        test('watchers see items added after they started listening', () async {
          final emissions = <List<String>>[];
          final sub = repo
              .watchItems('trip1')
              .listen((l) => emissions.add(l.map((i) => i.title).toList()));
          await Future<void>.delayed(Duration.zero);

          await addColosseum();
          await Future<void>.delayed(Duration.zero);

          expect(emissions.last, ['Colosseum']);
          await sub.cancel();
        });

        test('updateItem changes every field', () async {
          final item = await addColosseum();
          final later = DateTime(2027, 4, 11, 14);
          await repo.updateItem(
            tripId: 'trip1',
            itemId: item.id,
            title: 'Colosseum tour',
            time: later,
            meetingPoint: 'North gate',
            category: ItineraryCategory.activity,
          );

          final updated = (await items()).single;
          expect(updated.id, item.id);
          expect(updated.title, 'Colosseum tour');
          expect(updated.time, later);
          expect(updated.meetingPoint, 'North gate');
          expect(updated.category, ItineraryCategory.activity);
        });

        test('updateItem throws for a missing item', () async {
          await expectLater(
            repo.updateItem(
              tripId: 'trip1',
              itemId: 'nope',
              title: 'X',
              time: nineAm,
              meetingPoint: 'Y',
              category: ItineraryCategory.other,
            ),
            throwsA(anything),
          );
        });

        test(
          'deleteItem removes it and declines its pending requests',
          () async {
            final item = await addColosseum();
            await suggest(
              item.id,
              const ChangeProposal(meetingPoint: 'North gate'),
            );

            await repo.deleteItem(tripId: 'trip1', itemId: item.id);

            expect(await items(), isEmpty);
            expect((await requests()).single.status, ChangeStatus.declined);
          },
        );
      });

      group('suggestions', () {
        test('a suggestion is pending and snapshots the item', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(
              meetingPoint: 'North gate',
              note: 'South gate is closed',
            ),
          );

          final r = (await requests()).single;
          expect(r.id, isNotEmpty);
          expect(r.tripId, 'trip1');
          expect(r.itemId, item.id);
          expect(r.proposedBy, 'u2');
          expect(r.proposedByName, 'Ben');
          expect(r.status, ChangeStatus.pending);
          expect(r.proposedMeetingPoint, 'North gate');
          expect(r.proposedTitle, isNull);
          expect(r.proposedTime, isNull);
          expect(r.proposedCategory, isNull);
          expect(r.note, 'South gate is closed');
          expect(r.originalTitle, 'Colosseum');
          expect(r.originalTime, nineAm);
          expect(r.originalMeetingPoint, 'South gate');
          expect(r.originalCategory, ItineraryCategory.sightseeing);
        });

        test('a suggestion with no changes or a missing item throws', () async {
          final item = await addColosseum();
          await expectLater(
            suggest(item.id, const ChangeProposal(note: 'just a note')),
            throwsA(anything),
          );
          await expectLater(
            suggest('nope', const ChangeProposal(title: 'X')),
            throwsA(anything),
          );
        });

        test(
          'one pending suggestion per member, but members are independent',
          () async {
            final item = await addColosseum();
            await suggest(
              item.id,
              const ChangeProposal(meetingPoint: 'North gate'),
            );

            await expectLater(
              suggest(item.id, const ChangeProposal(title: 'Tour')),
              throwsA(anything),
            );
            await suggest(
              item.id,
              const ChangeProposal(title: 'Tour'),
              by: 'u3',
              byName: 'Cleo',
            );
            expect(await requests(), hasLength(2));
          },
        );

        test('a double tap leaves only one pending suggestion', () async {
          final item = await addColosseum();
          Future<Object?> tap() => suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          ).then<Object?>((_) => null, onError: (Object e) => e);

          final results = await Future.wait([tap(), tap()]);

          expect(results.whereType<StateError>(), hasLength(1));
          expect(await requests(), hasLength(1));
        });

        test(
          'a member can suggest again once the last one is decided',
          () async {
            final item = await addColosseum();
            await suggest(
              item.id,
              const ChangeProposal(meetingPoint: 'North gate'),
            );
            final first = (await requests()).single;
            await repo.declineChange(tripId: 'trip1', requestId: first.id);

            await suggest(
              item.id,
              const ChangeProposal(meetingPoint: 'East gate'),
            );

            expect(await requests(), hasLength(2));
          },
        );

        test('updateSuggestion replaces the proposal', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          final r = (await requests()).single;

          await repo.updateSuggestion(
            tripId: 'trip1',
            requestId: r.id,
            proposal: ChangeProposal(time: DateTime(2027, 4, 10, 10)),
          );

          final updated = (await requests()).single;
          expect(updated.id, r.id);
          expect(updated.status, ChangeStatus.pending);
          expect(updated.proposedTime, DateTime(2027, 4, 10, 10));
          expect(updated.proposedMeetingPoint, isNull);
        });

        test('updateSuggestion refreshes the snapshot of the item', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          await repo.updateItem(
            tripId: 'trip1',
            itemId: item.id,
            title: 'Colosseum',
            time: nineAm,
            meetingPoint: 'West gate',
            category: ItineraryCategory.sightseeing,
          );
          final r = (await requests()).single;

          await repo.updateSuggestion(
            tripId: 'trip1',
            requestId: r.id,
            proposal: const ChangeProposal(meetingPoint: 'North gate'),
          );

          expect((await requests()).single.originalMeetingPoint, 'West gate');
        });

        test('withdrawSuggestion deletes a pending request', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          final r = (await requests()).single;

          await repo.withdrawSuggestion(tripId: 'trip1', requestId: r.id);

          expect(await requests(), isEmpty);
        });
      });

      group('review', () {
        test('approve applies the change: South gate -> North gate', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          final r = (await requests()).single;
          expect((await items()).single.meetingPoint, 'South gate');

          await repo.approveChange(tripId: 'trip1', requestId: r.id);

          expect((await items()).single.meetingPoint, 'North gate');
          expect((await requests()).single.status, ChangeStatus.approved);
        });

        test('approve changes only the proposed fields', () async {
          final item = await addColosseum();
          await suggest(item.id, const ChangeProposal(title: 'Colosseum tour'));
          final r = (await requests()).single;

          await repo.approveChange(tripId: 'trip1', requestId: r.id);

          final updated = (await items()).single;
          expect(updated.title, 'Colosseum tour');
          expect(updated.time, nineAm);
          expect(updated.meetingPoint, 'South gate');
          expect(updated.category, ItineraryCategory.sightseeing);
        });

        test('approve can change every field at once', () async {
          final item = await addColosseum();
          final later = DateTime(2027, 4, 11, 14);
          await suggest(
            item.id,
            ChangeProposal(
              title: 'Colosseum tour',
              time: later,
              meetingPoint: 'North gate',
              category: ItineraryCategory.activity,
            ),
          );
          final r = (await requests()).single;

          await repo.approveChange(tripId: 'trip1', requestId: r.id);

          final updated = (await items()).single;
          expect(updated.title, 'Colosseum tour');
          expect(updated.time, later);
          expect(updated.meetingPoint, 'North gate');
          expect(updated.category, ItineraryCategory.activity);
        });

        test('decline keeps the item and marks the request declined', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          final r = (await requests()).single;

          await repo.declineChange(tripId: 'trip1', requestId: r.id);

          expect((await items()).single.meetingPoint, 'South gate');
          expect((await requests()).single.status, ChangeStatus.declined);
        });

        test('a decided request cannot be approved, declined, edited, or '
            'withdrawn', () async {
          final item = await addColosseum();
          await suggest(
            item.id,
            const ChangeProposal(meetingPoint: 'North gate'),
          );
          final r = (await requests()).single;
          await repo.approveChange(tripId: 'trip1', requestId: r.id);

          for (final action in <Future<void> Function()>[
            () => repo.approveChange(tripId: 'trip1', requestId: r.id),
            () => repo.declineChange(tripId: 'trip1', requestId: r.id),
            () => repo.updateSuggestion(
              tripId: 'trip1',
              requestId: r.id,
              proposal: const ChangeProposal(title: 'X'),
            ),
            () => repo.withdrawSuggestion(tripId: 'trip1', requestId: r.id),
          ]) {
            await expectLater(action(), throwsA(anything));
          }
          expect((await requests()).single.status, ChangeStatus.approved);
        });

        test('requests are newest first', () async {
          final item = await addColosseum();
          await suggest(item.id, const ChangeProposal(title: 'First'));
          await Future<void>.delayed(const Duration(milliseconds: 5));
          await suggest(
            item.id,
            const ChangeProposal(title: 'Second'),
            by: 'u3',
            byName: 'Cleo',
          );

          expect((await requests()).map((r) => r.proposedTitle), [
            'Second',
            'First',
          ]);
        });
      });
    });
  });
}
