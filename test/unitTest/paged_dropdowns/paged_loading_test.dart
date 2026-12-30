import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/utils/page_cursor.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';

class _Provider extends ChangeNotifier with PagedLoading {
  final PageCursor page = PageCursor();
  final RemoteSearch remote = RemoteSearch();
  List<int> items = [];
  bool searching = false;
  final List<List<Object?>> requests = [];

  /// Serves [total] records, `pageSize` at a time, like a server would.
  int total = 50;
  Future<List<int>> Function(String query, int offset)? override;

  Future<List<int>> _serve(String query, int offset) async {
    requests.add([query, offset]);
    if (override != null) return override!(query, offset);
    final end = (offset + page.pageSize).clamp(0, total);
    return [for (var i = offset; i < end; i++) i];
  }

  Future<void> firstPage(String query) async {
    final token = remote.begin();
    final result = await _serve(query, 0);
    if (!remote.isLatest(token)) return;
    items = result;
    page.startedWith(query, result.length);
  }

  Future<void> more() => loadMorePage<int>(
    page: page,
    remote: remote,
    searching: searching,
    fetchPage: _serve,
    append: (next) => items = [...items, ...next],
  );
}

void main() {
  group('PageCursor', () {
    test('a full page means there may be more; a short one does not', () {
      final c = PageCursor();
      c.startedWith('abc', 20);
      expect(c.hasMore, isTrue);
      expect(c.fetched, 20);
      expect(c.query, 'abc');

      c.appended(20);
      expect(c.hasMore, isTrue);
      expect(c.fetched, 40);

      c.appended(7);
      expect(c.hasMore, isFalse);
      expect(c.fetched, 47);
    });

    test('a custom page size is honoured', () {
      final c = PageCursor(pageSize: 50);
      c.startedWith('', 20);
      expect(c.hasMore, isFalse, reason: '20 < 50');
      c.startedWith('', 50);
      expect(c.hasMore, isTrue);
    });

    test('a new search forgets the old paging; reset clears it', () {
      final c = PageCursor()..startedWith('a', 20);
      c.appended(20);
      c.startedWith('b', 3);
      expect(c.query, 'b');
      expect(c.fetched, 3);
      expect(c.hasMore, isFalse);

      c.reset();
      expect(c.fetched, 0);
      expect(c.query, '');
    });
  });

  group('PagedLoading.loadMorePage', () {
    test(
      'appends the next page at the right offset, using the same query',
      () async {
        final p = _Provider();
        await p.firstPage('van');
        expect(p.items.length, 20);

        await p.more();
        expect(p.items.length, 40);
        expect(p.requests.last, ['van', 20]);

        await p.more();
        expect(p.items.length, 50);
        expect(p.requests.last, ['van', 40]);
        expect(p.page.hasMore, isFalse, reason: 'short page ends the list');
      },
    );

    test('stops asking once the end is reached', () async {
      final p = _Provider()..total = 30;
      await p.firstPage('');
      await p.more();
      expect(p.items.length, 30);

      final before = p.requests.length;
      await p.more();
      await p.more();
      expect(p.requests.length, before, reason: 'no request past the end');
    });

    test('nothing to load when the first page was short', () async {
      final p = _Provider()..total = 5;
      await p.firstPage('');
      await p.more();
      expect(p.requests.length, 1);
    });

    test('ignored while the first page is still loading', () async {
      final p = _Provider();
      await p.firstPage('');
      p.searching = true;
      await p.more();
      expect(p.requests.length, 1);
    });

    test(
      'a second call while a page is in flight does not double-fetch',
      () async {
        final p = _Provider();
        await p.firstPage('');
        final gate = Completer<List<int>>();
        p.override = (q, o) => gate.future;

        final a = p.more();
        final b = p.more();
        gate.complete([100, 101]);
        await Future.wait([a, b]);

        expect(p.requests.length, 2, reason: 'first page + exactly one more');
      },
    );

    test('a page superseded by a new search is dropped', () async {
      final p = _Provider();
      await p.firstPage('old');
      final gate = Completer<List<int>>();
      p.override = (q, o) => gate.future;

      final pending = p.more();

      /// The user types: a fresh search takes over before the page returns.
      p.override = null;
      await p.firstPage('new');
      final afterNewSearch = List<int>.of(p.items);

      gate.complete([999]);
      await pending;

      expect(p.items, afterNewSearch, reason: 'stale page not appended');
      expect(p.items.contains(999), isFalse);
      expect(p.page.query, 'new');
    });

    test('a failed page keeps the list and can be retried', () async {
      final p = _Provider();
      await p.firstPage('');
      p.override = (q, o) async => throw Exception('offline');

      await p.more();
      expect(p.items.length, 20);
      expect(p.page.loadingMore, isFalse);
      expect(p.page.hasMore, isTrue, reason: 'still worth asking again');

      p.override = null;
      await p.more();
      expect(p.items.length, 40);
    });

    test('notifies listeners around the load so a spinner can show', () async {
      final p = _Provider();
      await p.firstPage('');
      final states = <bool>[];
      p.addListener(() => states.add(p.page.loadingMore));

      await p.more();
      expect(states, [true, false]);
    });
  });
}
