import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../models/change_request.dart';
import '../../../models/itinerary_category.dart';
import '../../../models/itinerary_item.dart';
import 'itinerary_repository.dart';

/// Stores items at `trips/{tripId}/itinerary/{itemId}` and requests at
/// `trips/{tripId}/changeRequests/{requestId}`.
class FirestoreItineraryRepository implements ItineraryRepository {
  final FirebaseFirestore _db;

  FirestoreItineraryRepository(this._db);

  // suggestions run one at a time, so a double tap sees the first one
  Future<void> _lastSuggestion = Future.value();

  CollectionReference<Map<String, dynamic>> _items(String tripId) =>
      _db.collection('trips').doc(tripId).collection('itinerary');

  CollectionReference<Map<String, dynamic>> _requests(String tripId) =>
      _db.collection('trips').doc(tripId).collection('changeRequests');

  @override
  Stream<List<ItineraryItem>> watchItems(String tripId) => _items(tripId)
      .orderBy('time')
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            _itemFromDoc(tripId, doc.id, doc.data()),
        ],
      );

  @override
  Stream<List<ChangeRequest>> watchChangeRequests(String tripId) =>
      _requests(tripId)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs)
                _requestFromDoc(tripId, doc.id, doc.data()),
            ],
          );

  @override
  Future<void> addItem({
    required String tripId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    await _items(tripId).add({
      'title': title,
      'time': Timestamp.fromDate(time),
      'meetingPoint': meetingPoint,
      'category': category.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> updateItem({
    required String tripId,
    required String itemId,
    required String title,
    required DateTime time,
    required String meetingPoint,
    required ItineraryCategory category,
  }) async {
    // update() fails if the document doesn't exist.
    await _items(tripId).doc(itemId).update({
      'title': title,
      'time': Timestamp.fromDate(time),
      'meetingPoint': meetingPoint,
      'category': category.name,
    });
  }

  @override
  Future<void> deleteItem({
    required String tripId,
    required String itemId,
  }) async {
    final pending = await _pendingFor(tripId, itemId).get();
    final batch = _db.batch();
    batch.delete(_items(tripId).doc(itemId));
    for (final doc in pending.docs) {
      batch.update(doc.reference, {'status': ChangeStatus.declined.name});
    }
    await batch.commit();
  }

  @override
  Future<void> suggestChange({
    required String tripId,
    required String itemId,
    required String proposedBy,
    required String proposedByName,
    required ChangeProposal proposal,
  }) {
    final result = _lastSuggestion.then(
      (_) => _suggest(tripId, itemId, proposedBy, proposedByName, proposal),
    );
    _lastSuggestion = result.catchError((_) {});
    return result;
  }

  Future<void> _suggest(
    String tripId,
    String itemId,
    String proposedBy,
    String proposedByName,
    ChangeProposal proposal,
  ) async {
    if (!proposal.hasChanges) throw ArgumentError('Nothing to change');
    final itemDoc = await _items(tripId).doc(itemId).get();
    final itemData = itemDoc.data();
    if (itemData == null) throw StateError('Item $itemId not found');
    final existing = await _pendingFor(
      tripId,
      itemId,
    ).where('proposedBy', isEqualTo: proposedBy).limit(1).get();
    if (existing.docs.isNotEmpty) {
      throw StateError('Already has a pending suggestion');
    }

    await _requests(tripId).add({
      'itemId': itemId,
      'proposedBy': proposedBy,
      'proposedByName': proposedByName,
      'status': ChangeStatus.pending.name,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      ..._snapshotOf(itemData),
      ..._proposalFields(proposal, clearMissing: false),
    });
  }

  @override
  Future<void> updateSuggestion({
    required String tripId,
    required String requestId,
    required ChangeProposal proposal,
  }) async {
    if (!proposal.hasChanges) throw ArgumentError('Nothing to change');
    final ref = _requests(tripId).doc(requestId);
    await _db.runTransaction((tx) async {
      final data = _requirePending(await tx.get(ref), requestId);
      final itemRef = _items(tripId).doc(data['itemId'] as String);
      final itemData = (await tx.get(itemRef)).data();
      if (itemData == null) throw StateError('Item not found');
      tx.update(ref, {
        'updatedAt': FieldValue.serverTimestamp(),
        ..._snapshotOf(itemData),
        ..._proposalFields(proposal, clearMissing: true),
      });
    });
  }

  @override
  Future<void> withdrawSuggestion({
    required String tripId,
    required String requestId,
  }) async {
    final ref = _requests(tripId).doc(requestId);
    await _db.runTransaction((tx) async {
      _requirePending(await tx.get(ref), requestId);
      tx.delete(ref);
    });
  }

  @override
  Future<void> approveChange({
    required String tripId,
    required String requestId,
  }) async {
    final ref = _requests(tripId).doc(requestId);
    // one transaction, so the item and the request never disagree
    await _db.runTransaction((tx) async {
      final data = _requirePending(await tx.get(ref), requestId);
      final itemRef = _items(tripId).doc(data['itemId'] as String);
      if (!(await tx.get(itemRef)).exists) throw StateError('Item not found');
      tx.update(itemRef, {
        if (data['proposedTitle'] != null) 'title': data['proposedTitle'],
        if (data['proposedTime'] != null) 'time': data['proposedTime'],
        if (data['proposedMeetingPoint'] != null)
          'meetingPoint': data['proposedMeetingPoint'],
        if (data['proposedCategory'] != null)
          'category': data['proposedCategory'],
      });
      tx.update(ref, {'status': ChangeStatus.approved.name});
    });
  }

  @override
  Future<void> declineChange({
    required String tripId,
    required String requestId,
  }) async {
    final ref = _requests(tripId).doc(requestId);
    await _db.runTransaction((tx) async {
      _requirePending(await tx.get(ref), requestId);
      tx.update(ref, {'status': ChangeStatus.declined.name});
    });
  }

  Query<Map<String, dynamic>> _pendingFor(String tripId, String itemId) =>
      _requests(tripId)
          .where('itemId', isEqualTo: itemId)
          .where('status', isEqualTo: ChangeStatus.pending.name);

  Map<String, dynamic> _requirePending(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    String requestId,
  ) {
    final data = snapshot.data();
    if (data == null) throw StateError('Request $requestId not found');
    if (data['status'] != ChangeStatus.pending.name) {
      throw StateError('Request $requestId is no longer pending');
    }
    return data;
  }

  Map<String, dynamic> _snapshotOf(Map<String, dynamic> item) => {
    'originalTitle': item['title'],
    'originalTime': item['time'],
    'originalMeetingPoint': item['meetingPoint'],
    'originalCategory': item['category'] ?? ItineraryCategory.other.name,
  };

  /// Proposal values to write; [clearMissing] removes fields no longer proposed.
  Map<String, dynamic> _proposalFields(
    ChangeProposal p, {
    required bool clearMissing,
  }) {
    final fields = <String, Object?>{
      'proposedTitle': p.title,
      'proposedTime': p.time == null ? null : Timestamp.fromDate(p.time!),
      'proposedMeetingPoint': p.meetingPoint,
      'proposedCategory': p.category?.name,
      'note': p.note,
    };
    return {
      for (final e in fields.entries)
        if (e.value != null)
          e.key: e.value
        else if (clearMissing)
          e.key: FieldValue.delete(),
    };
  }

  ItineraryItem _itemFromDoc(
    String tripId,
    String id,
    Map<String, dynamic> data,
  ) => ItineraryItem(
    id: id,
    tripId: tripId,
    title: data['title'] as String,
    time: (data['time'] as Timestamp).toDate(),
    meetingPoint: data['meetingPoint'] as String,
    category: ItineraryCategory.fromName(data['category'] as String?),
  );

  ChangeRequest _requestFromDoc(
    String tripId,
    String id,
    Map<String, dynamic> data,
  ) {
    // timestamps are null locally until the server sets them
    final createdAt =
        (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    final proposedCategory = data['proposedCategory'] as String?;
    return ChangeRequest(
      id: id,
      tripId: tripId,
      itemId: data['itemId'] as String,
      proposedBy: data['proposedBy'] as String,
      proposedByName: data['proposedByName'] as String,
      createdAt: createdAt,
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? createdAt,
      status: ChangeStatus.values.firstWhere(
        (s) => s.name == data['status'],
        orElse: () => ChangeStatus.pending,
      ),
      originalTitle: data['originalTitle'] as String,
      originalTime: (data['originalTime'] as Timestamp).toDate(),
      originalMeetingPoint: data['originalMeetingPoint'] as String,
      originalCategory: ItineraryCategory.fromName(
        data['originalCategory'] as String?,
      ),
      proposedTitle: data['proposedTitle'] as String?,
      proposedTime: (data['proposedTime'] as Timestamp?)?.toDate(),
      proposedMeetingPoint: data['proposedMeetingPoint'] as String?,
      proposedCategory: proposedCategory == null
          ? null
          : ItineraryCategory.fromName(proposedCategory),
      note: data['note'] as String?,
    );
  }
}
