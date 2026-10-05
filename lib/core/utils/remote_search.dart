import 'dart:async';

/// Debounce + "latest request wins" bookkeeping for server-side dropdown
/// search.
///
/// Typing calls [schedule] per keystroke; only the last one within [delay]
/// fires. Each fetch takes a [begin] token and checks [isLatest] before
/// applying its result, so a slow response for an older query can never
/// overwrite a newer one.
class RemoteSearch {
  RemoteSearch({this.delay = const Duration(milliseconds: 400)});

  final Duration delay;
  Timer? _timer;
  int _id = 0;

  void schedule(void Function() run) {
    _timer?.cancel();
    _timer = Timer(delay, run);
  }

  void cancelPending() => _timer?.cancel();

  int begin() => ++_id;

  bool isLatest(int token) => token == _id;

  void dispose() => _timer?.cancel();
}
