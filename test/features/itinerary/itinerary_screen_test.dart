import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/app.dart';
import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/data/repositories.dart';
import 'package:final_project/features/itinerary/data/in_memory_itinerary_repository.dart';
import 'package:final_project/features/itinerary/data/itinerary_repository.dart';
import 'package:final_project/models/itinerary_category.dart';
import 'package:final_project/routes.dart';

void main() {
  final me = AuthService.testUser.id;
  late InMemoryTripRepository trips;
  late InMemoryItineraryRepository itinerary;

  setUp(() {
    trips = InMemoryTripRepository();
    itinerary = InMemoryItineraryRepository();
  });

  /// A trip on Apr 10–12 2027 that I'm in, with the Colosseum on Day 1.
  Future<String> seedTrip({required String organizerId}) async {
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
      time: DateTime(2027, 4, 10, 9),
      meetingPoint: 'South gate',
      category: ItineraryCategory.sightseeing,
    );
    return trip.id;
  }

  Future<void> openItinerary(WidgetTester tester, String tripId) async {
    await tester.pumpWidget(
      TripSyncApp(
        repositories: Repositories(trips: trips, itinerary: itinerary),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(Routes.itinerary, arguments: tripId);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'organizer sees the add button but no Review without suggestions',
    (tester) async {
      await openItinerary(tester, await seedTrip(organizerId: me));

      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('Review suggestions'), findsNothing);
      expect(find.text('Colosseum'), findsOneWidget);
      expect(find.text('9:00 AM'), findsOneWidget);
    },
  );

  testWidgets('organizer sees Review suggestions once there is one', (
    tester,
  ) async {
    final tripId = await seedTrip(organizerId: me);
    await tester.runAsync(() async {
      final item = (await itinerary.watchItems(tripId).first).single;
      await itinerary.suggestChange(
        tripId: tripId,
        itemId: item.id,
        proposedBy: 'u3',
        proposedByName: 'Ben',
        proposal: const ChangeProposal(meetingPoint: 'North gate'),
      );
    });

    await openItinerary(tester, tripId);

    expect(find.text('Review suggestions'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('a member sees the plan but no organizer controls', (
    tester,
  ) async {
    await openItinerary(tester, await seedTrip(organizerId: 'u9'));

    expect(find.text('Colosseum'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Review suggestions'), findsNothing);
    expect(find.byTooltip('Suggestion history'), findsNothing);
  });

  testWidgets('organizer opens the history with nothing pending', (
    tester,
  ) async {
    await openItinerary(tester, await seedTrip(organizerId: me));

    await tester.tap(find.byTooltip('Suggestion history'));
    await tester.pumpAndSettle();

    expect(find.text('Review Suggestions'), findsOneWidget);
    expect(find.text('No reviewed suggestions yet.'), findsOneWidget);
  });

  testWidgets('organizer adds an item and it appears on the day', (
    tester,
  ) async {
    await openItinerary(tester, await seedTrip(organizerId: me));

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Lunch');
    await tester.enterText(
      find.widgetWithText(TextField, 'Meeting point'),
      'Roscioli',
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Food'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Itinerary'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Roscioli'), findsOneWidget);
  });

  testWidgets('organizer deletes an item from its edit page', (tester) async {
    await openItinerary(tester, await seedTrip(organizerId: me));

    await tester.tap(find.text('Colosseum'));
    await tester.pumpAndSettle();
    expect(find.text('Edit item'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Colosseum'), findsNothing);
    expect(
      find.text('Nothing planned yet. Tap + to add an item.'),
      findsOneWidget,
    );
  });

  testWidgets('a member taps an item to suggest a change', (tester) async {
    await openItinerary(tester, await seedTrip(organizerId: 'u9'));

    await tester.tap(find.text('Colosseum'));
    await tester.pumpAndSettle();

    expect(find.text('Suggest Change'), findsOneWidget);
  });

  testWidgets('an item before the trip gets its own Before chip', (
    tester,
  ) async {
    final tripId = await seedTrip(organizerId: me);
    await itinerary.addItem(
      tripId: tripId,
      title: 'Meet at airport',
      time: DateTime(2027, 4, 9, 18),
      meetingPoint: 'Terminal 3',
      category: ItineraryCategory.transport,
    );
    await openItinerary(tester, tripId);
    expect(find.text('Meet at airport'), findsNothing);

    await tester.tap(find.text('Before'));
    await tester.pumpAndSettle();

    expect(find.text('Meet at airport'), findsOneWidget);
    expect(find.text('Colosseum'), findsNothing);
  });
}
