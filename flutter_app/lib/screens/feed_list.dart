import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../models/feed_filter.dart';
import '../services/network_monitor.dart';
import '../viewmodels/paged_feed.dart';
import '../widgets/adaptive_shell.dart';
import '../widgets/common.dart';

/// Shared body for the Announcements and Events tabs: search, filter chips, pull to refresh,
/// infinite scroll, the offline banner, and a reload when the connection returns.
class FeedList<T> extends StatefulWidget {
  const FeedList({
    super.key,
    required this.feed,
    required this.searchHint,
    required this.chips,
    required this.itemBuilder,
    required this.emptyText,
    required this.onFilter,
    required this.onRefresh,
  });

  final PagedFeed<T> feed;
  final String searchHint;
  final List<Widget> chips;
  final Widget Function(BuildContext, T) itemBuilder;
  final String emptyText;
  final ValueChanged<FeedFilter> onFilter;
  final Future<void> Function() onRefresh;

  @override
  State<FeedList<T>> createState() => _FeedListState<T>();
}

class _FeedListState<T> extends State<FeedList<T>> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) widget.feed.loadMore();
    });
    NetworkMonitor.instance.online.addListener(_onlineChanged);
  }

  void _onlineChanged() {
    // Swap the saved copy for live posts as soon as the connection is back.
    if (NetworkMonitor.instance.online.value && widget.feed.showingSaved) widget.onRefresh();
  }

  @override
  void dispose() {
    NetworkMonitor.instance.online.removeListener(_onlineChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    final items = feed.items;
    return ContentWidth(
      child: Column(children: [
        const SizedBox(height: 8),
        SearchField(
          hint: widget.searchHint,
          initial: feed.filter.query,
          debounce: const Duration(milliseconds: 350),
          onChanged: (q) => widget.onFilter(feed.filter.withQuery(q)),
        ),
        const SizedBox(height: 10),
        ChipRow(children: widget.chips),
        if (feed.showingSaved) const OfflineBanner(),
        if (feed.refreshing) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: items == null
                ? ListView(children: const [EmptyState('Something went wrong. Pull down to try again.', icon: Icons.wifi_off)])
                : items.isEmpty && !feed.refreshing
                    ? ListView(children: [
                        EmptyState(feed.filter == FeedFilter.defaults
                            ? widget.emptyText
                            : 'No matches. Try a different filter or search.'),
                      ])
                    : ListView.separated(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(16, 12, 16, shellBottomInset(context)),
                        itemCount: items.length + (feed.loadingMore ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (c, i) => i >= items.length
                            ? const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                            : widget.itemBuilder(c, items[i]),
                      ),
          ),
        ),
      ]),
    );
  }
}

/// Department chips are limited to the user's own department (others never reach them).
List<String> visibleDepartmentChips(String? myDept) => Departments.selectable.where((d) => d == myDept).toList();
