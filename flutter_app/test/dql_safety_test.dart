// Regression test ensuring parameterized DQL across `lib/messages_repository.dart`.
//
// Interpolating user-controlled values directly into DQL strings risks query
// injection (e.g., breaking out of quotes to run `EVICT FROM messages`). All
// mutable values must be bound via `:param` placeholders and `arguments:`.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('messages_repository.dart DQL safety', () {
    late String source;

    setUpAll(() {
      source = File('lib/messages_repository.dart').readAsStringSync();
    });

    test('uses named parameter binding for every mutable query value', () {
      expect(source, contains(':user'), reason: 'upsertUser binding missing');
      expect(
        source,
        contains(':message'),
        reason: 'INSERT messages binding missing',
      );
      expect(
        source,
        contains(':userId'),
        reason: 'messages observer userId binding missing',
      );
      expect(
        source,
        contains(':id'),
        reason: 'WHERE _id = :id binding missing',
      );
      expect(
        source,
        contains(':batchId'),
        reason: 'WHERE batchId = :batchId binding missing',
      );
      expect(
        source,
        contains(':reactions'),
        reason: 'SET reactions binding missing',
      );
    });

    test('no Dart string interpolation inside DQL queries', () {
      // Match all string literals passed to execute, registerObserver, or
      // registerSubscription, including adjacent multi-line string literals.
      final callBlocks = RegExp(
        r'\.(?:execute|registerObserver|registerSubscription)\(\s*((?:"[^"]*"\s*)+)',
      ).allMatches(source);

      expect(
        callBlocks.isNotEmpty,
        isTrue,
        reason: 'No DQL calls found in lib/messages_repository.dart',
      );

      final shortInterp = RegExp(r'\$[a-zA-Z_{][a-zA-Z0-9_]*');
      for (final m in callBlocks) {
        final queryLiteralBlock = m.group(1)!;
        expect(
          queryLiteralBlock,
          isNot(contains(r'${')),
          reason: 'Found `\${` inside DQL: $queryLiteralBlock',
        );
        final hit = shortInterp.firstMatch(queryLiteralBlock);
        expect(
          hit,
          isNull,
          reason: hit == null
              ? ''
              : 'Found `${hit.group(0)}` interpolation inside DQL: '
                  '$queryLiteralBlock — use `:param` and `arguments:` instead.',
        );
      }
    });
  });
}
