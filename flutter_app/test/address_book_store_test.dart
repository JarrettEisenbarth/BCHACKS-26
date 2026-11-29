import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/address_book_store.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/user.dart';

void main() {
  group('AddressBookStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('auto-enrolls peer on incoming unicast and persists across restarts',
        () async {
      final alice = await LocalUser.generate(name: 'Alice');
      final bob = await LocalUser.generate(name: 'Bob');
      final charlie = await LocalUser.generate(name: 'Charlie');

      final store = AddressBookStore();
      await store.load();
      expect(store.contacts, isEmpty);

      final t1 = DateTime.utc(2026, 11, 28, 22, 0);
      final incomingFromBob = Message(
        id: 'm1',
        senderId: bob.id,
        recipientId: alice.id,
        senderName: 'Bob',
        senderPublicKey: bob.user.publicKey,
        drawing: const {'strokes': []},
        timestamp: t1,
      );

      // Unaddressed message or message addressed to someone else is ignored.
      final unaddressed = Message(
        id: 'm2',
        senderId: charlie.id,
        recipientId: null,
        senderName: 'Charlie',
        drawing: const {'strokes': []},
        timestamp: t1,
      );
      final outgoingFromAlice = Message(
        id: 'm3',
        senderId: alice.id,
        recipientId: charlie.id,
        drawing: const {'strokes': []},
        timestamp: t1,
      );

      final changed = await store.enrollFromMessages(
        [incomingFromBob, unaddressed, outgoingFromAlice],
        localUserId: alice.id,
      );

      expect(changed, isTrue);
      expect(store.contacts.length, 1);
      expect(store.contacts.first.userId, bob.id);
      expect(store.contacts.first.displayName, 'Bob');
      expect(store.contacts.first.publicKey, bob.user.publicKey);

      // Re-running with identical data is a no-op (returns false).
      final repeatChanged = await store.enrollFromMessages(
        [incomingFromBob],
        localUserId: alice.id,
      );
      expect(repeatChanged, isFalse);

      // Restart store from SharedPreferences -> Bob is still enrolled.
      final reloaded = AddressBookStore();
      await reloaded.load();
      expect(reloaded.contacts.length, 1);
      expect(reloaded.getContact(bob.id)?.publicKey, bob.user.publicKey);
    });

    test('preserves local nickname when remote peer updates display name',
        () async {
      final alice = await LocalUser.generate(name: 'Alice');
      final bob = await LocalUser.generate(name: 'Bob');

      final store = AddressBookStore();
      await store.load();

      await store.enrollFromMessages(
        [
          Message(
            id: 'm1',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: const {'strokes': []},
            timestamp: DateTime.utc(2026, 11, 28, 22, 0),
          ),
        ],
        localUserId: alice.id,
      );

      await store.setNickname(bob.id, 'Bobby');
      expect(store.getContact(bob.id)?.displayName, 'Bobby');

      // Remote name changes to "Robert" via synced User record.
      await store.enrollFromMessages(
        const [],
        localUserId: alice.id,
        knownUsersById: {
          bob.id: bob.user.copyWith(name: 'Robert'),
        },
      );

      final updated = store.getContact(bob.id)!;
      expect(updated.name, 'Robert');
      expect(updated.displayName, 'Bobby');
    });

    test(
      'removing a contact prevents old messages from resurrecting them until a newer unicast arrives',
      () async {
        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');

        final store = AddressBookStore();
        await store.load();

        final oldMsg = Message(
          id: 'm-old',
          senderId: bob.id,
          recipientId: alice.id,
          senderName: 'Bob',
          senderPublicKey: bob.user.publicKey,
          drawing: const {'strokes': []},
          timestamp: DateTime.utc(2026, 11, 28, 22, 0),
        );

        await store.enrollFromMessages([oldMsg], localUserId: alice.id);
        expect(store.contacts.length, 1);

        // User deletes Bob at 22:05.
        await store.removeContact(
          bob.id,
          now: DateTime.utc(2026, 11, 28, 22, 5),
        );
        expect(store.contacts, isEmpty);

        // Observer re-emits oldMsg -> Bob stays deleted!
        await store.enrollFromMessages([oldMsg], localUserId: alice.id);
        expect(store.contacts, isEmpty);

        // Bob sends a brand-new unicast at 22:10 -> re-enrolled!
        final newMsg = Message(
          id: 'm-new',
          senderId: bob.id,
          recipientId: alice.id,
          senderName: 'Bob Returns',
          senderPublicKey: bob.user.publicKey,
          drawing: const {'strokes': []},
          timestamp: DateTime.utc(2026, 11, 28, 22, 10),
        );
        await store.enrollFromMessages(
          [oldMsg, newMsg],
          localUserId: alice.id,
        );
        expect(store.contacts.length, 1);
        expect(store.getContact(bob.id)?.displayName, 'Bob Returns');
      },
    );
  });
}
