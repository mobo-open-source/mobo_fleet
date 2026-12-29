import 'package:flutter/foundation.dart';

import 'remote_search.dart';

/// Bookkeeping for "load the next page when a dropdown is scrolled to its
/// end".
///
/// A dropdown's first fetch returns one page; a FULL page means there may be
/// more behind it. This remembers the query that page came from (so the next
/// page continues the same search), how many records the server has handed
/// over (the next page's `offset` — not the local list length, which can
/// differ, e.g. after a record is created from the form itself) and whether
/// a further page is worth asking for.
class PageCursor {
  PageCursor({this.pageSize = 20});

  final int pageSize;

  /// The query the current results were fetched with.
  String query = '';

  /// Records the server has returned for [query] so far.
  int fetched = 0;

  bool hasMore = false;
  bool loadingMore = false;

  /// A fresh search returned [received] records for [query].
  void startedWith(String query, int received) {
    this.query = query;
    fetched = received;
    hasMore = received >= pageSize;
    loadingMore = false;
  }

  /// A further page returned [received] records.
  void appended(int received) {
    fetched += received;
    hasMore = received >= pageSize;
  }

  void reset() {
    query = '';
    fetched = 0;
    hasMore = false;
    loadingMore = false;
  }
}

/// The "next page" flow shared by every provider that backs a paged dropdown.
mixin PagedLoading on ChangeNotifier {
  /// Run when a dropdown's list is scrolled to its end. Does nothing while a
  /// fetch is already in flight ([searching] covers the first page) or when
  /// the last page came back short (nothing more to load).
  ///
  /// Uses the same [RemoteSearch] token scheme as the search itself: typing a
  /// new query supersedes the page, so its result is dropped instead of being
  /// appended to the wrong list. A failed page keeps what is already shown,
  /// and the next scroll to the end retries.
  Future<void> loadMorePage<T>({
    required PageCursor page,
    required RemoteSearch remote,
    required bool searching,
    required Future<List<T>> Function(String query, int offset) fetchPage,
    required void Function(List<T> next) append,
  }) async {
    if (!page.hasMore || page.loadingMore || searching) return;
    final token = remote.begin();
    try {
      page.loadingMore = true;
      notifyListeners();
      final next = await fetchPage(page.query, page.fetched);
      if (!remote.isLatest(token)) return;
      append(next);
      page.appended(next.length);
    } catch (_) {
      // The rows already loaded stay; scrolling on asks for the page again.
    } finally {
      if (remote.isLatest(token)) {
        page.loadingMore = false;
        notifyListeners();
      }
    }
  }
}
