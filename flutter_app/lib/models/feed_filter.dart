import 'package:flutter/foundation.dart';

import '../core/constants.dart';

/// Immutable filter, search and sort state for the Announcements and Events feeds. Applied on
/// the server (see the repositories), so matches past the first loaded page are found.
@immutable
class FeedFilter {
  /// Everything the user's audience rule already allows.
  static const scopeAll = 'all';

  /// General (campus-wide) posts only.
  static const scopeGeneral = PostVisibility.general;

  static const sortNewest = 'newest';
  static const sortOldest = 'oldest';

  /// Events that have not ended, soonest first.
  static const timeUpcoming = 'upcoming';

  /// Events that already ended, most recent first.
  static const timePast = 'past';

  /// Every event, latest start first.
  static const timeAll = 'all';

  /// [scopeAll], [scopeGeneral], or a department code.
  final String scope;

  /// Trimmed search text; empty for no search.
  final String query;

  /// Announcements only.
  final String sort;

  /// Announcements only: urgent priority only.
  final bool urgentOnly;

  /// Events only.
  final String timeframe;

  const FeedFilter({
    this.scope = scopeAll,
    this.query = '',
    this.sort = sortNewest,
    this.urgentOnly = false,
    this.timeframe = timeUpcoming,
  });

  static const defaults = FeedFilter();

  FeedFilter withScope(String scope) =>
      FeedFilter(scope: scope, query: query, sort: sort, urgentOnly: urgentOnly, timeframe: timeframe);

  FeedFilter withQuery(String? query) => FeedFilter(
      scope: scope, query: (query ?? '').trim(), sort: sort, urgentOnly: urgentOnly, timeframe: timeframe);

  FeedFilter withSort(String sort) =>
      FeedFilter(scope: scope, query: query, sort: sort, urgentOnly: urgentOnly, timeframe: timeframe);

  FeedFilter withUrgentOnly(bool urgentOnly) =>
      FeedFilter(scope: scope, query: query, sort: sort, urgentOnly: urgentOnly, timeframe: timeframe);

  FeedFilter withTimeframe(String timeframe) =>
      FeedFilter(scope: scope, query: query, sort: sort, urgentOnly: urgentOnly, timeframe: timeframe);

  /// True when [scope] names a department rather than All/General.
  bool get isDepartmentScope => scope != scopeAll && scope != scopeGeneral;

  @override
  bool operator ==(Object other) =>
      other is FeedFilter &&
      other.scope == scope &&
      other.query == query &&
      other.sort == sort &&
      other.urgentOnly == urgentOnly &&
      other.timeframe == timeframe;

  @override
  int get hashCode => Object.hash(scope, query, sort, urgentOnly, timeframe);
}
