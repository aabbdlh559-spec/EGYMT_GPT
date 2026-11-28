import 'dart:async';

/// Small stream helpers used to build "my groups" / "my friends" lists without
/// an extra package. They are plain Dart so they can be unit-tested.
class KeyedStreamMerge {
  KeyedStreamMerge._();

  /// Turns a stream of key sets into a stream of the values behind those keys.
  ///
  /// - A value stream is opened for each key that appears and closed when the key
  ///   disappears, so a list never contains anything whose key is not in [keys].
  /// - Nothing is emitted until every currently-listed key has produced a first
  ///   event, so the list does not flicker while it is being assembled.
  /// - A `null` value (for example a deleted document) or an error on one key
  ///   (for example a document the user may no longer read) drops only that key.
  static Stream<List<T>> merge<T>({
    required Stream<Set<String>> keys,
    required Stream<T?> Function(String key) open,
  }) {
    late StreamController<List<T>> controller;
    StreamSubscription<Set<String>>? keysSubscription;
    final subscriptions = <String, StreamSubscription<T?>>{};
    final values = <String, T>{};
    final waiting = <String>{};
    var order = <String>[];

    void emit() {
      if (controller.isClosed || waiting.isNotEmpty) return;
      final result = <T>[];
      for (final key in order) {
        if (values.containsKey(key)) result.add(values[key] as T);
      }
      controller.add(result);
    }

    void onKeys(Set<String> next) {
      order = next.toList();
      final removed =
          subscriptions.keys.where((key) => !next.contains(key)).toList();
      for (final key in removed) {
        subscriptions.remove(key)?.cancel();
        values.remove(key);
        waiting.remove(key);
      }
      final added = next.where((key) => !subscriptions.containsKey(key)).toList();
      // Mark every new key as pending before listening, so a stream that answers
      // synchronously cannot make us emit a half-built list.
      waiting.addAll(added);
      for (final key in added) {
        subscriptions[key] = open(key).listen(
          (value) {
            if (value == null) {
              values.remove(key);
            } else {
              values[key] = value;
            }
            waiting.remove(key);
            emit();
          },
          onError: (Object error) {
            values.remove(key);
            waiting.remove(key);
            emit();
          },
        );
      }
      emit();
    }

    controller = StreamController<List<T>>(
      onListen: () {
        keysSubscription = keys.listen(
          onKeys,
          onError: (Object error, StackTrace stackTrace) =>
              controller.addError(error, stackTrace),
        );
      },
      onCancel: () async {
        await keysSubscription?.cancel();
        for (final subscription in subscriptions.values) {
          await subscription.cancel();
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }
}

/// Combines the latest values of several streams (like rxdart's combineLatest).
class StreamCombine {
  StreamCombine._();

  static Stream<R> latest2<A, B, R>(
    Stream<A> first,
    Stream<B> second,
    R Function(A a, B b) combine,
  ) {
    late StreamController<R> controller;
    StreamSubscription<A>? firstSubscription;
    StreamSubscription<B>? secondSubscription;
    A? lastA;
    B? lastB;
    var hasA = false;
    var hasB = false;

    void emit() {
      if (!hasA || !hasB || controller.isClosed) return;
      controller.add(combine(lastA as A, lastB as B));
    }

    controller = StreamController<R>(
      onListen: () {
        firstSubscription = first.listen(
          (value) {
            lastA = value;
            hasA = true;
            emit();
          },
          onError: (Object error, StackTrace stackTrace) =>
              controller.addError(error, stackTrace),
        );
        secondSubscription = second.listen(
          (value) {
            lastB = value;
            hasB = true;
            emit();
          },
          onError: (Object error, StackTrace stackTrace) =>
              controller.addError(error, stackTrace),
        );
      },
      onCancel: () async {
        await firstSubscription?.cancel();
        await secondSubscription?.cancel();
      },
    );
    return controller.stream;
  }

  static Stream<R> latest3<A, B, C, R>(
    Stream<A> first,
    Stream<B> second,
    Stream<C> third,
    R Function(A a, B b, C c) combine,
  ) {
    final firstTwo = latest2<A, B, List<Object?>>(
      first,
      second,
      (a, b) => <Object?>[a, b],
    );
    return latest2<List<Object?>, C, R>(
      firstTwo,
      third,
      (ab, c) => combine(ab[0] as A, ab[1] as B, c),
    );
  }
}
