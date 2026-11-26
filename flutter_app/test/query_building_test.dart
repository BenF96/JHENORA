import 'package:campusmate/models/feed_filter.dart';
import 'package:campusmate/network/supabase_client.dart';
import 'package:campusmate/repositories/base_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('applyFeedFilter', () {
    test('absorbs the audience or=() into a single and=()', () {
      final filter = BaseRepository.approvedFilter('BSIT', 'created_at.desc');
      BaseRepository.applyFeedFilter(filter, FeedFilter.defaults.withScope('BSIT'), [], ['title']);
      expect(filter.containsKey('or'), isFalse);
      expect(filter['and'], '(or(visibility.eq.general,department.eq.BSIT),visibility.eq.department,department.eq."BSIT")');
      expect(filter['status'], 'eq.approved');
    });

    test('search is quoted, wildcard-safe and matched across columns', () {
      final filter = <String, String>{};
      BaseRepository.applyFeedFilter(filter, FeedFilter.defaults.withQuery('50% "off", (now)*'), [], ['title', 'what']);
      expect(filter['and'], r'(or(title.ilike."*50 off , (now)*",what.ilike."*50 off , (now)*"))');
    });

    test('nothing to add leaves the map without and=', () {
      final filter = <String, String>{'status': 'eq.approved'};
      BaseRepository.applyFeedFilter(filter, FeedFilter.defaults, [], ['title']);
      expect(filter.containsKey('and'), isFalse);
    });

    test('no department means general posts only', () {
      expect(BaseRepository.approvedFilter(null, 'x')['visibility'], 'eq.general');
      expect(BaseRepository.approvedFilter('', 'x').containsKey('or'), isFalse);
    });
  });

  test('query values are percent-encoded with %20, never +', () {
    final uri = SupabaseClient.buildUri('rest/v1/announcements', {'and': '(title.ilike."*a b*")', 'order': 'created_at.desc'});
    expect(uri.toString(), contains('title.ilike.%22*a%20b*%22'));
    expect(uri.toString(), isNot(contains('+')));
  });

  test('error messages come from Supabase bodies', () {
    expect(SupabaseClient.extractErrorMessage(400, '{"msg":"Password too weak"}'), 'Password too weak');
    expect(SupabaseClient.extractErrorMessage(409, '{"message":"duplicate key"}'), 'duplicate key');
    expect(SupabaseClient.extractErrorMessage(500, 'not json'), 'Request failed: 500');
    expect(SupabaseClient.extractErrorMessage(401, ''), 'Request failed: 401');
  });
}
