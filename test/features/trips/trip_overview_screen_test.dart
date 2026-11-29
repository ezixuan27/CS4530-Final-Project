import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:final_project/app.dart';
import 'package:final_project/data/auth_service.dart';
import 'package:final_project/data/in_memory_trip_repository.dart';
import 'package:final_project/data/repositories.dart';
import 'package:final_project/models/trip.dart';
import 'package:final_project/routes.dart';

void main() {
  late InMemoryTripRepository trips;
  final me = AuthService.testUser.id;

  setUp(() => trips = InMemoryTripRepository());

  Future<Trip> makeTrip(String organizerId) => trips.createTrip(
    name: 'Italy Getaway',
    destination: 'Rome',
    startDate: DateTime(2027, 4, 10),
    endDate: DateTime(2027, 4, 18),
    organizerId: organizerId,
  );

  // signed in by default, then push the overview for tripId
  Future<void> openOverview(WidgetTester tester, String tripId) async {
    await tester.pumpWidget(
      TripSyncApp(repositories: Repositories(trips: trips)),
    );
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(Routes.tripOverview, arguments: tripId);
    await tester.pumpAndSettle();
  }

  Finder appBarTitle(String title) =>
      find.descendant(of: find.byType(AppBar), matching: find.text(title));

  testWidgets('shows the trip info', (tester) async {
    final trip = await makeTrip(me);
    await openOverview(tester, trip.id);

    expect(appBarTitle('Italy Getaway'), findsOneWidget);
    expect(find.text('Rome'), findsOneWidget);
    expect(find.text('Apr 10, 2027 – Apr 18, 2027'), findsOneWidget);
    expect(find.text('1 member'), findsOneWidget);
  });

  testWidgets('organizer sees the invite code, members do not', (tester) async {
    final mine = await makeTrip(me);
    await openOverview(tester, mine.id);
    expect(find.text('Invite code: ${mine.inviteCode}'), findsOneWidget);

    final theirs = await makeTrip('friend');
    await trips.joinTrip(theirs.inviteCode, me);
    await openOverview(tester, theirs.id);
    expect(find.textContaining(theirs.inviteCode), findsNothing);
  });

  testWidgets('member count updates when someone joins', (tester) async {
    final trip = await makeTrip(me);
    await openOverview(tester, trip.id);
    expect(find.text('1 member'), findsOneWidget);

    await trips.joinTrip(trip.inviteCode, 'friend');
    await tester.pumpAndSettle();
    expect(find.text('2 members'), findsOneWidget);
  });

  testWidgets('Itinerary, Polls, Expenses open with this trip id', (
    tester,
  ) async {
    final trip = await makeTrip(me);
    await openOverview(tester, trip.id);

    for (final (label, title) in [
      ('Itinerary', 'Itinerary'),
      ('Polls', 'Vote for an Activity'),
      ('Expenses', 'Expenses'),
    ]) {
      await tester.tap(find.widgetWithText(ListTile, label));
      await tester.pumpAndSettle();
      expect(appBarTitle(title), findsOneWidget);
      final top = tester.element(find.byType(Scaffold).last);
      expect(ModalRoute.of(top)?.settings.arguments, trip.id);

      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('unknown trip or one I am not in shows Trip not found', (
    tester,
  ) async {
    await openOverview(tester, 'nope');
    expect(find.text('Trip not found.'), findsOneWidget);

    final notMine = await makeTrip('friend');
    await openOverview(tester, notMine.id);
    expect(find.text('Trip not found.'), findsOneWidget);
  });
}
