import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'quran_audio_service.dart';

/// Pemutar audio adzan bawaan aplikasi (assets/audio/adzan.mp3) untuk
/// pratinjau maupun pemutaran manual dari aplikasi.
class AdzanAudioService extends ChangeNotifier {
  AdzanAudioService._internal();

  static final AdzanAudioService instance = AdzanAudioService._internal();

  static const String assetPath = 'assets/audio/adzan.mp3';

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  Future<void> Function()? onStopExternalAdzan;

  bool _loading = false;
  bool _playing = false;
  String? _error;

  bool get isLoading => _loading;
  bool get isPlaying => _playing;
  String? get error => _error;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    _stateSub = player.playerStateStream.listen((state) {
      final completed = state.processingState == ProcessingState.completed;
      final nextPlaying = !completed && state.playing;
      if (completed) {
        unawaited(player.stop());
      }
      if (_playing != nextPlaying) {
        _playing = nextPlaying;
        notifyListeners();
      }
    });
    return player;
  }

  Future<void> play() async {
    _error = null;
    _loading = true;
    notifyListeners();
    try {
      if (QuranAudioService.instance.isPlaying) {
        await QuranAudioService.instance.togglePlayPause();
      }
      final player = _ensurePlayer();
      await player.setAsset(assetPath);
      _loading = false;
      _playing = true;
      notifyListeners();
      unawaited(player.play());
    } catch (_) {
      _loading = false;
      _playing = false;
      _error = 'Audio adzan belum dapat diputar.';
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _error = null;
    _loading = false;
    _playing = false;
    try {
      await _player?.stop();
    } catch (_) {}
    try {
      await onStopExternalAdzan?.call();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> toggle() async {
    if (_playing || _loading) {
      await stop();
    } else {
      await play();
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _player?.dispose();
    super.dispose();
  }
}
