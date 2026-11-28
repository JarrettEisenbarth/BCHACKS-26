import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/user.dart';

void main() {
  final uuidV4Pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  group('generateId', () {
    test('returns a valid UUID v4 string', () {
      final id = generateId();
      expect(uuidV4Pattern.hasMatch(id), true);
    });

    test('produces unique IDs on consecutive calls', () {
      final ids = List.generate(100, (_) => generateId()).toSet();
      expect(ids.length, 100);
    });
  });

  group('User model', () {
    test('generates a UUID v4 id and defaults fields when omitted', () {
      final before = DateTime.now().toUtc();
      final user = User(name: 'Alice');
      final after = DateTime.now().toUtc();

      expect(uuidV4Pattern.hasMatch(user.id), true);
      expect(user.name, 'Alice');
      expect(user.deleted, false);
      expect(user.createdAt.isUtc, true);
      expect(
        user.createdAt.isAfter(before) ||
            user.createdAt.isAtSameMomentAs(before),
        true,
      );
      expect(
        user.createdAt.isBefore(after) ||
            user.createdAt.isAtSameMomentAs(after),
        true,
      );
    });

    test('preserves an explicit id when provided', () {
      final user = User(id: 'user-alice', name: 'Alice');
      expect(user.id, 'user-alice');
    });

    test('fromJson creates a User with correct fields', () {
      final json = {
        '_id': 'user-1',
        'name': 'Bob',
        'deleted': false,
        'createdAt': '2026-11-28T20:00:00.000Z',
      };

      final user = User.fromJson(json);

      expect(user.id, 'user-1');
      expect(user.name, 'Bob');
      expect(user.deleted, false);
      expect(user.createdAt, DateTime.utc(2026, 11, 28, 20));
    });

    test('fromJson and toJson roundtrip', () {
      final original = {
        '_id': 'user-rt-1',
        'name': 'Charlie',
        'deleted': true,
        'createdAt': '2026-11-28T21:15:00.000Z',
      };

      final user = User.fromJson(original);
      final result = user.toJson();

      expect(result, equals(original));
    });

    test('copyWith updates specified fields', () {
      final createdAt = DateTime.utc(2026, 11, 28, 20);
      final original = User(
        id: 'user-1',
        name: 'Alice',
        createdAt: createdAt,
      );

      final updated = original.copyWith(name: 'Alicia', deleted: true);

      expect(updated.id, 'user-1');
      expect(updated.name, 'Alicia');
      expect(updated.deleted, true);
      expect(updated.createdAt, createdAt);
    });

    test('works with Message via generated id and Message.fromUsers', () {
      final alice = User(name: 'Alice');
      final bob = User(name: 'Bob');

      final message = Message.fromUsers(
        sender: alice,
        recipient: bob,
        drawing: const {'strokes': []},
      );

      expect(message.senderId, alice.id);
      expect(message.recipientId, bob.id);
      expect(message.isFrom(alice), true);
      expect(message.isFrom(bob), false);
      expect(message.isFor(bob), true);
      expect(message.isFor(alice), false);

      final roundtripped = Message.fromJson(message.toJson());
      expect(roundtripped.isFrom(alice), true);
      expect(roundtripped.isFor(bob), true);
    });
  });
}
