import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/auth_service.dart';
import '../../../models/expense.dart';
import '../data/expense_repository.dart';

/// State and logic for a trip's Expenses screen (Story 8).
class ExpenseViewModel extends ChangeNotifier {
  final ExpenseRepository _repository;
  final AuthService _auth;
  final String tripId;

  late final StreamSubscription<List<Expense>> _subscription;
  bool _isLoading = true;
  bool _isSaving = false;
  List<Expense> _expenses = const [];
  String? _loadError;

  /// Starts listening to the trip's expenses right away, once.
  ExpenseViewModel({
    required this._repository,
    required this._auth,
    required this.tripId,
  }) {
    _subscription = _repository.watchExpenses(tripId).listen((expenses) {
      _expenses = expenses;
      _isLoading = false;
      notifyListeners();
    }, onError: _onLoadError);
  }

  void _onLoadError(Object _) {
    _isLoading = false;
    _loadError = 'Could not load expenses. Try again later.';
    notifyListeners();
  }

  bool get isLoading => _isLoading;

  /// Set when the expenses can't be loaded (e.g. permission or network error).
  String? get loadError => _loadError;

  bool get isSaving => _isSaving;

  /// Newest first.
  List<Expense> get expenses => _expenses;

  /// Saves an expense paid by the current user.
  /// Returns an error message to show, or null on success.
  Future<String?> addExpense({
    required String description,
    required String amount,
  }) async {
    final (error, trimmed, cents) = _validate(description, amount);
    if (error != null) return error;

    final user = _auth.currentUser;
    return _save(
      () => _repository.addExpense(
        tripId: tripId,
        description: trimmed,
        amountInCents: cents,
        paidBy: user.id,
        paidByName: user.name,
      ),
    );
  }

  /// Only the person who paid can edit an expense.
  bool canEdit(Expense expense) => expense.paidBy == _auth.currentUser.id;

  /// Changes [expense]'s description and amount (payer only).
  /// Returns an error message to show, or null on success.
  Future<String?> editExpense(
    Expense expense, {
    required String description,
    required String amount,
  }) async {
    if (!canEdit(expense)) {
      return 'Only the person who paid can edit this expense.';
    }
    final (error, trimmed, cents) = _validate(description, amount);
    if (error != null) return error;

    return _save(
      () => _repository.updateExpense(
        tripId: tripId,
        expenseId: expense.id,
        description: trimmed,
        amountInCents: cents,
      ),
    );
  }

  /// Shared add/edit checks. Returns (error, trimmed description, cents);
  /// the last two are only meaningful when error is null.
  static (String?, String, int) _validate(String description, String amount) {
    final trimmed = description.trim();
    if (trimmed.isEmpty) return ('Enter what the expense was for.', '', 0);
    final cents = parseAmountToCents(amount);
    if (cents == null) {
      return ('Enter an amount greater than 0, e.g. 48 or 12.50.', '', 0);
    }
    if (cents > maxCents) {
      return ("Amount can't be more than €999,999,999.", '', 0);
    }
    return (null, trimmed, cents);
  }

  Future<String?> _save(Future<void> Function() write) async {
    _isSaving = true;
    notifyListeners();
    try {
      await write();
      return null;
    } catch (_) {
      return 'Could not save the expense. Try again.';
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Largest amount allowed: €999,999,999.
  static const maxCents = 99999999900;

  /// "48" -> 4800, "12.5" -> 1250. Null if not a positive amount with at
  /// most two decimals. Parses digits directly to avoid float rounding.
  /// Huge inputs return more than [maxCents] instead of overflowing.
  static int? parseAmountToCents(String input) {
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(input.trim());
    if (match == null) return null;
    final digits = match.group(1)!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.length > 12) return maxCents + 1;
    final euros = int.parse(digits);
    final cents = int.parse((match.group(2) ?? '0').padRight(2, '0'));
    final total = euros * 100 + cents;
    return total > 0 ? total : null;
  }

  /// 4800 -> "€48", 4850 -> "€48.50".
  static String formatCents(int cents) {
    final euros = cents ~/ 100;
    final rest = cents % 100;
    return rest == 0 ? '€$euros' : '€$euros.${rest.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
