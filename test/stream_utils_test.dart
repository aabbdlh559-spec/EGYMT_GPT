import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/common/stream_utils.dart';

void main() {
  test('KeyedStreamMerge emits an empty list when there are no keys', () async {
    final result = await KeyedStreamMerge.merge<String>(
      keys: Stream<Set<String>>.value(<String>{}),
      open: (key) => Stream<String?>.value(key),
    ).first;
    expect(result, isEmpty);
  });

  test('KeyedStreamMerge opens only the requested keys and drops missing items', () async {
    final opened = <String>[];
    final result = await KeyedStreamMerge.merge<String>(
      keys: Stream<Set<String>>.value(<String>{'a', 'b', 'c'}),
      open: (key) {
        opened.add(key);
        return Stream<String?>.value(key == 'b' ? null : key.toUpperCase());
      },
    ).first;
    expect(opened.toSet(), {'a', 'b', 'c'});
    expect(result.toSet(), {'A', 'C'});
  });

  test('KeyedStreamMerge follows a key set that shrinks', () async {
    final keys = StreamController<Set<String>>();
    final emitted = <List<String>>[];
    final sub = KeyedStreamMerge.merge<String>(
      keys: keys.stream,
      open: (key) => Stream<String?>.value(key),
    ).listen(emitted.add);
    keys.add(<String>{'a', 'b'});
    await Future<void>.delayed(Duration.zero);
    keys.add(<String>{'a'});
    await Future<void>.delayed(Duration.zero);
    expect(emitted.last, ['a']);
    await sub.cancel();
    await keys.close();
  });
}
