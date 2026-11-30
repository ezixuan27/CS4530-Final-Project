import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/auth_service.dart';
import '../../../data/trip_repository.dart';
import '../../../models/change_request.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import '../../../models/trip.dart';
import '../data/itinerary_repository.dart';

/// State and logic for a trip's Itinerary screen (Story 5).
class ItineraryViewModel extends ChangeNotifier {
  ItineraryViewModel({
    required ItineraryRepository repository,
    required TripRepository trips,
    required AuthService auth,
    required this.tripId,
    DateTime? now,
  }) : _repository = repository,
       _userId = auth.currentUser.id,
       _today = _dayOnly(now ?? DateTime.now()) {
    _itemsSub = repository.watchItems(tripId).listen((items) {
      _items = items;
      _itemsLoaded = true;
      _notify();
    }, onError: _onLoadError);
    _requestsSub = repository.watchChangeRequests(tripId).listen((requests) {
      _requests = requests;
      _notify();
    }, onError: _onLoadError);
    _tripSub = trips.watchTrip(tripId).listen((trip) {
      _trip = trip;
      _tripLoaded = true;
      _notify();
    }, onError: _onLoadError);
  }

  // e.g. permission-denied once Firestore test mode expires; stop the spinner
  void _onLoadError(Object _) {
    _loadError = 'Could not load the itinerary. Try again later.';
    _itemsLoaded = true;
    _tripLoaded = true;
    _notify();
  }

  /// How far before or after the trip an item can be dated.
  static const allowedDaysOutsideTrip = 30;

  final String tripId;
  final ItineraryRepository _repository;
  final String _userId;
  final DateTime _today;
  late final StreamSubscription<List<ItineraryItem>> _itemsSub;
  late final StreamSubscription<List<ChangeRequest>> _requestsSub;
  late final StreamSubscription<Trip?> _tripSub;

  List<ItineraryItem> _items = const [];
  List<ChangeRequest> _requests = const [];
  Trip? _trip;
  bool _itemsLoaded = false;
  bool _tripLoaded = false;
  bool _isSaving = false;
  bool _disposed = false;
  DateTime? _selectedDay;
  String? _loadError;

  bool get isLoading => !_itemsLoaded || !_tripLoaded;
  bool get isSaving => _isSaving;

  /// Set if any of the live data failed to load.
  String? get loadError => _loadError;

  /// Null if the trip doesn't exist or this user not in.
  Trip? get trip => _trip?.roleOf(_userId) == null ? null : _trip;

  bool get isOrganizer => _trip?.roleOf(_userId) == TripRole.organizer;

  /// Every trip day, plus one Before and one After tab if items fall outside
  /// the trip, in order.
  List<DateTime> get days {
    final result = <DateTime>{};
    final t = trip;
    if (t != null) {
      final last = _dayOnly(t.endDate);
      for (
        var d = _dayOnly(t.startDate);
        !d.isAfter(last);
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        result.add(d);
      }
    }
    for (final item in _items) {
      result.add(_tabOf(item.time));
    }
    return result.toList()..sort();
  }

  /// The tab [time] belongs to; Before is the day before the trip and After
  /// the day after it.
  DateTime _tabOf(DateTime time) {
    final day = _dayOnly(time);
    final t = trip;
    if (t == null) return day;
    final start = _dayOnly(t.startDate);
    final end = _dayOnly(t.endDate);
    if (day.isBefore(start)) {
      return DateTime(start.year, start.month, start.day - 1);
    }
    if (day.isAfter(end)) return DateTime(end.year, end.month, end.day + 1);
    return day;
  }

  /// Whether [day] is the Before or After tab.
  bool isOutsideTrip(DateTime day) {
    final t = trip;
    if (t == null) return false;
    return day.isBefore(_dayOnly(t.startDate)) ||
        day.isAfter(_dayOnly(t.endDate));
  }

  /// The chosen day; starts on today if it's a trip day, otherwise Day 1.
  DateTime? get selectedDay {
    final all = days;
    if (all.contains(_selectedDay)) return _selectedDay;
    if (all.contains(_today)) return _today;
    final t = trip;
    if (t != null) return _dayOnly(t.startDate);
    return all.isEmpty ? null : all.first;
  }

  /// The chip label: the day number and date, or Before / After.
  String dayLabel(DateTime day) {
    final t = trip;
    final date = formatMonthDay(day);
    if (t == null) return date;
    final start = _dayOnly(t.startDate);
    if (day.isBefore(start)) return 'Before';
    if (day.isAfter(_dayOnly(t.endDate))) return 'After';
    final number = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return 'Day ${number + 1} · $date';
  }

  /// The items in [day]'s tab, earliest first.
  List<ItineraryItem> itemsFor(DateTime day) =>
      _items.where((i) => _tabOf(i.time) == day).toList();

  /// Pending suggestions across the trip, for the organizer's Review button.
  int get pendingCount => _requests.where((r) => r.isPending).length;

  int pendingCountFor(String itemId) =>
      _requests.where((r) => r.itemId == itemId && r.isPending).length;

  /// Whether I have a pending suggestion for [itemId].
  bool hasMyPending(String itemId) => _requests.any(
    (r) => r.itemId == itemId && r.proposedBy == _userId && r.isPending,
  );

  DateTime get firstAllowedDay {
    final start = _dayOnly(trip?.startDate ?? _today);
    return DateTime(
      start.year,
      start.month,
      start.day - allowedDaysOutsideTrip,
    );
  }

  DateTime get lastAllowedDay {
    final end = _dayOnly(trip?.endDate ?? _today);
    return DateTime(end.year, end.month, end.day + allowedDaysOutsideTrip);
  }

  /// 9 AM on the selected day, as a starting point for a new item.
  DateTime get newItemTime {
    final day = selectedDay ?? _today;
    return DateTime(day.year, day.month, day.day, 9);
  }

  void selectDay(DateTime day) {
    _selectedDay = day;
    _notify();
  }

  /// Adds an item (organizer only) and shows its day.
  /// Returns an error message to show, or null on success.
  Future<String?> addItem({
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    if (!isOrganizer) return 'Only the organizer can add items.';
    final error = _validate(title, time, meetingPoint);
    if (error != null) return error;
    final result = await _save(
      () => _repository.addItem(
        tripId: tripId,
        title: title.trim(),
        time: time,
        meetingPoint: meetingPoint.trim(),
        category: category,
      ),
    );
    if (result == null) selectDay(_tabOf(time));
    return result;
  }

  /// Changes every field of [item] (organizer only).
  /// Returns an error message to show, or null on success.
  Future<String?> editItem(
    ItineraryItem item, {
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    if (!isOrganizer) return 'Only the organizer can edit items.';
    final error = _validate(title, time, meetingPoint);
    if (error != null) return error;
    final result = await _save(
      () => _repository.updateItem(
        tripId: tripId,
        itemId: item.id,
        title: title.trim(),
        time: time,
        meetingPoint: meetingPoint.trim(),
        category: category,
      ),
    );
    if (result == null) selectDay(_tabOf(time));
    return result;
  }

  /// Deletes [item] and declines its pending suggestions (organizer only).
  /// Returns an error message to show, or null on success.
  Future<String?> deleteItem(ItineraryItem item) async {
    if (!isOrganizer) return 'Only the organizer can delete items.';
    return _save(() => _repository.deleteItem(tripId: tripId, itemId: item.id));
  }

  String? _validate(String title, DateTime time, String meetingPoint) =>
      validateFields(
        title: title,
        time: time,
        meetingPoint: meetingPoint,
        firstDay: firstAllowedDay,
        lastDay: lastAllowedDay,
      );

  /// The error for an item's fields, or null if they're fine.
  /// Shared with Suggest Change so both follow the same rules.
  static String? validateFields({
    required String title,
    required DateTime time,
    required String meetingPoint,
    required DateTime firstDay,
    required DateTime lastDay,
  }) {
    if (title.trim().isEmpty) return 'Enter a title.';
    if (meetingPoint.trim().isEmpty) return 'Enter a meeting point.';
    final day = _dayOnly(time);
    if (day.isBefore(firstDay) || day.isAfter(lastDay)) {
      return 'Pick a date within $allowedDaysOutsideTrip days of the trip.';
    }
    return null;
  }

  Future<String?> _save(Future<void> Function() action) async {
    // not null, or the screen would treat the ignored tap as done and pop
    if (_isSaving) return 'Already saving.';
    _isSaving = true;
    _notify();
    try {
      await action();
      return null;
    } catch (_) {
      return 'Could not save. Try again.';
    } finally {
      _isSaving = false;
      _notify();
    }
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// Month and day.
  static String formatMonthDay(DateTime d) =>
      '${_months[d.month - 1]} ${d.day}';

  /// Weekday, month and day.
  static String formatDay(DateTime d) =>
      '${_weekdays[d.weekday - 1]}, ${formatMonthDay(d)}';

  /// 12-hour time with AM/PM.
  static String formatTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  // the screen can close while saving
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _itemsSub.cancel();
    _requestsSub.cancel();
    _tripSub.cancel();
    super.dispose();
  }
}
