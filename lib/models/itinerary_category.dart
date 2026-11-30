/// What kind of stop an itinerary item is (Story 5).
enum ItineraryCategory {
  sightseeing('Sightseeing'),
  food('Food'),
  transport('Transport'),
  lodging('Lodging'),
  activity('Activity'),
  other('Other');

  const ItineraryCategory(this.label);

  final String label;

  /// The category named [name], or [other] if unknown.
  static ItineraryCategory fromName(String? name) {
    for (final category in values) {
      if (category.name == name) return category;
    }
    return other;
  }
}
