import 'dart:async';

/// A broadcast stream of one-time UI messages (snackbars, toasts). Unlike state, a message is
/// delivered once to whoever is listening and never replayed, which is what `utils/Event.java`
/// did for LiveData.
class MessageChannel {
  final _controller = StreamController<String>.broadcast();

  Stream<String> get stream => _controller.stream;

  void send(String message) {
    if (!_controller.isClosed) _controller.add(message);
  }

  void close() => _controller.close();
}

/// Safe int parsing for JSON numbers that may be null, int, double or a numeric string.
int asInt(Object? value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

/// JSON value as a nullable string.
String? asString(Object? value) => value?.toString();

/// Removes null entries, matching Gson's default of omitting nulls from request bodies. A
/// PATCH therefore leaves columns it sends as null untouched; send "" to actually clear one.
Map<String, Object?> withoutNulls(Map<String, Object?> map) =>
    Map.fromEntries(map.entries.where((e) => e.value != null));
