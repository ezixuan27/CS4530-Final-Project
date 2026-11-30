import 'package:flutter/material.dart';

import '../../../models/itinerary_category.dart';

/// The icon and color shown for each category.
extension ItineraryCategoryStyle on ItineraryCategory {
  IconData get icon => switch (this) {
    ItineraryCategory.sightseeing => Icons.museum,
    ItineraryCategory.food => Icons.restaurant,
    ItineraryCategory.transport => Icons.train,
    ItineraryCategory.lodging => Icons.hotel,
    ItineraryCategory.activity => Icons.local_activity,
    ItineraryCategory.other => Icons.place,
  };

  Color get color => switch (this) {
    ItineraryCategory.sightseeing => Colors.deepPurple,
    ItineraryCategory.food => Colors.orange.shade800,
    ItineraryCategory.transport => Colors.blue.shade700,
    ItineraryCategory.lodging => Colors.teal,
    ItineraryCategory.activity => Colors.pink,
    ItineraryCategory.other => Colors.blueGrey,
  };
}
