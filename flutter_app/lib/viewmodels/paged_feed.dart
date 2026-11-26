import '../core/constants.dart';
import '../models/feed_filter.dart';
import '../repositories/base_repository.dart';

/// Infinite-scroll state for a server-filtered feed, shared by the Announcements and Events
/// tabs. Restarting bumps a generation number so responses for a superseded filter are dropped.
class PagedFeed<T> {
  PagedFeed(this._fetch, this._onChanged);

  final Future<PageResult<T>> Function(String? dept, FeedFilter filter, int offset, int limit) _fetch;
  final void Function() _onChanged;

  /// Null after a failed first load with nothing saved, so the UI can tell error from empty.
  List<T>? items = [];
  FeedFilter filter = FeedFilter.defaults;
  bool loadingMore = false;
  bool refreshing = false;

  /// True while [items] is the offline copy because the server was unreachable.
  bool showingSaved = false;

  String? _dept;
  int _offset = 0;
  bool _hasMore = true;
  bool _fetching = false;
  int _generation = 0;

  /// (Re)starts from the first page.
  Future<void> reload(String? dept) async {
    _dept = dept;
    _offset = 0;
    _hasMore = true;
    _fetching = true;
    refreshing = true;
    loadingMore = false;
    final gen = ++_generation;
    _onChanged();
    try {
      final r = await _fetch(dept, filter, 0, kPageSize);
      if (gen != _generation) return;
      items = r.items;
      showingSaved = r.fromCache;
      _offset = r.items.length;
      _hasMore = !r.fromCache && r.items.length == kPageSize;
    } catch (_) {
      if (gen != _generation) return;
      items = null;
    } finally {
      if (gen == _generation) {
        _fetching = false;
        refreshing = false;
        _onChanged();
      }
    }
  }

  /// Applies [f], reloading from page one if it changed.
  Future<void> setFilter(FeedFilter f) async {
    if (f == filter) return;
    filter = f;
    await reload(_dept);
  }

  /// Appends the next page. Safe to call repeatedly from a scroll listener.
  Future<void> loadMore() async {
    if (_fetching || !_hasMore) return;
    _fetching = true;
    loadingMore = true;
    final gen = _generation;
    _onChanged();
    try {
      final r = await _fetch(_dept, filter, _offset, kPageSize);
      if (gen != _generation) return;
      _offset += r.items.length;
      _hasMore = r.items.length == kPageSize;
      items = [...?items, ...r.items];
    } catch (_) {
      // Keep the loaded pages; scrolling again retries.
    } finally {
      if (gen == _generation) {
        _fetching = false;
        loadingMore = false;
        _onChanged();
      }
    }
  }
}
