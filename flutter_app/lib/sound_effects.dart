import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Short UI sounds in assets/sounds/.
enum Sfx {
  open('open'),
  close('close'),
  hiOpen('hiopen'),
  hiClose('hiclose'),
  openHold('openhold'),
  openHoldLow('openholdlow'),
  notif('notif'),
  error('error');

  final String file;
  const Sfx(this.file);
}

/// Plays [Sfx] without blocking the UI. Mixes with other audio (music keeps
/// playing) and never throws.
class SoundEffects {
  SoundEffects._();

  static bool enabled = !_inTest;

  /// Called for every [play], even when [enabled] is false. For tests.
  @visibleForTesting
  static void Function(Sfx sfx)? onPlay;

  static final bool _inTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  static final Map<Sfx, AudioPlayer> _players = {};
  static bool _contextSet = false;

  /// [interrupt] stops any other sound first (e.g. error cuts off the press).
  static void play(Sfx sfx, {bool interrupt = false}) {
    onPlay?.call(sfx);
    if (!enabled) return;
    unawaited(_play(sfx, interrupt));
  }

  static Future<void> _play(Sfx sfx, bool interrupt) async {
    try {
      if (interrupt) {
        for (final e in _players.entries) {
          if (e.key != sfx) unawaited(e.value.stop());
        }
      }
      if (!_contextSet) {
        _contextSet = true;
        await AudioPlayer.global.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
              .build(),
        );
      }
      final player =
          _players[sfx] ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      await player.stop();
      await player.play(
        AssetSource('sounds/${sfx.file}.ogg'),
        mode: PlayerMode.lowLatency,
      );
    } catch (e) {
      debugPrint('sound ${sfx.file} failed: $e');
    }
  }
}
