import 'dart:io' show Platform;

import 'package:ditto_live/ditto_live.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:permission_handler/permission_handler.dart';

/// Owns the Ditto instance lifecycle: permissions, config, open,
/// identity/auth, sync start/stop, and shutdown.
class DittoManager {
  final String databaseId =
      dotenv.env['DITTO_DATABASE_ID'] ?? (throw Exception("env not found"));
  final String token = dotenv.env['DITTO_DEVELOPMENT_TOKEN'] ??
      (throw Exception("env not found"));
  final String serverUrl =
      dotenv.env['DITTO_SERVER_URL'] ?? (throw Exception("env not found"));

  Ditto? _ditto;

  /// The ready Ditto instance. Only valid after [open] has completed.
  Ditto get ditto => _ditto!;

  bool get isSyncActive => _ditto?.sync.isActive ?? false;

  /// Initializes the Ditto instance with necessary permissions and configuration.
  Future<Ditto> open() async {
    const isTestMode = bool.fromEnvironment(
      'INTEGRATION_TEST_MODE',
      defaultValue: false,
    );

    final isMobilePlatform = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (isMobilePlatform && !isTestMode) {
      await [
        Permission.bluetoothConnect,
        Permission.bluetoothAdvertise,
        Permission.nearbyWifiDevices,
        Permission.bluetoothScan,
        Permission.notification,
      ].request();
    }

    await Ditto.init();

    DittoLogger.isEnabled = true;
    DittoLogger.minimumLogLevel = LogLevel.debug;

    final config = DittoConfig(
      databaseID: databaseId,
      connect: DittoConfigConnectServer(url: serverUrl),
    );
    final ditto = await Ditto.open(config);
    _ditto = ditto;

    await ditto.auth.setExpirationHandler((ditto, timeUntilExpiration) async {
      final authResult = await ditto.auth.login(
        token: token,
        provider: Authenticator.developmentProvider,
      );
      if (authResult.exception != null) {
        throw authResult.exception!;
      }
    });

    ditto.sync.start();

    return ditto;
  }

  void startSync() => _ditto?.sync.start();

  void stopSync() => _ditto?.sync.stop();

  Future<void> close() async {
    final instance = _ditto;
    _ditto = null;
    if (instance != null && !instance.isClosed) {
      await instance.close();
    }
  }
}
