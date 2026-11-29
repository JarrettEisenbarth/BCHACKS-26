import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/local_user_store.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/user.dart';

void main() {
  final uuidV4Pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  group('LocalUserStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('assigns a new UUID v4 userId and key pair on first launch', () async {
      const store = LocalUserStore();

      final localUser = await store.loadOrCreate();

      expect(uuidV4Pattern.hasMatch(localUser.id), true);
      expect(localUser.user.publicKey, isNotNull);
      expect(localUser.user.publicKey, isNotEmpty);
    });

    test('restores the same userId and private key on subsequent launches',
        () async {
      const store = LocalUserStore();

      final firstLaunch = await store.loadOrCreate(defaultName: 'Alice');
      final secondLaunch = await store.loadOrCreate();

      expect(secondLaunch.id, firstLaunch.id);
      expect(secondLaunch.user, equals(firstLaunch.user));

      // Verify restored key pair can decrypt messages sent to firstLaunch.user.
      final bob = await LocalUser.generate(name: 'Bob');
      final encrypted = await Message.createEncrypted(
        sender: bob,
        recipient: firstLaunch.user,
        drawing: const {'stroke': [1, 2, 3]},
      );
      expect(
        await encrypted.decryptDrawing(secondLaunch),
        equals(const {'stroke': [1, 2, 3]}),
      );
    });

    test('clear causes next launch to assign a new distinct userId', () async {
      const store = LocalUserStore();

      final firstUser = await store.loadOrCreate();
      await store.clear();
      final newUser = await store.loadOrCreate();

      expect(newUser.id, isNot(equals(firstUser.id)));
      expect(newUser.user.publicKey, isNot(equals(firstUser.user.publicKey)));
    });
  });
}
