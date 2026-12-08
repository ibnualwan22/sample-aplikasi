import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:qcf_quran_lite/qcf_quran_lite.dart';

import 'quran_reading_service.dart';

typedef QuranQari = ({String code, String name, String folder});

const List<QuranQari> kQuranQaris = [
  (
    code: '05',
    name: 'Syekh Misyari Rasyid Al-Afasy',
    folder: 'Misyari-Rasyid-Al-Afasi',
  ),
  (
    code: '03',
    name: 'Syekh Abdurrahman As-Sudais',
    folder: 'Abdurrahman-as-Sudais',
  ),
  (
    code: '01',
    name: 'Syekh Abdullah Al-Juhany',
    folder: 'Abdullah-Al-Juhany',
  ),
  (
    code: '02',
    name: 'Syekh Abdul Muhsin Al-Qasim',
    folder: 'Abdul-Muhsin-Al-Qasim',
  ),
  (
    code: '04',
    name: 'Syekh Ibrahim Al-Dossari',
    folder: 'Ibrahim-Al-Dossari',
  ),
  (
    code: '06',
    name: 'Syekh Yasser Al-Dosari',
    folder: 'Yasser-Al-Dosari',
  ),
];

/// Pengontrol audio murottal Al-Qur'an per ayat (menggunakan CDN equran.id v2).
class QuranAudioService extends ChangeNotifier {
  QuranAudioService._internal() {
    _stateSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        unawaited(_handleCompleted());
      }
      notifyListeners();
    });
    _posSub = _player.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });
    _durSub = _player.durationStream.listen((dur) {
      _duration = dur ?? Duration.zero;
      notifyListeners();
    });
  }

  static final QuranAudioService instance = QuranAudioService._internal();

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;

  int? _surah;
  int? _ayah;
  String _qariCode = '05';
  bool _autoNext = true;
  bool _repeat = false;
  bool _loading = false;
  String? _error;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  int? get currentSurah => _surah;
  int? get currentAyah => _ayah;
  String get qariCode => _qariCode;
  bool get autoNext => _autoNext;
  bool get repeat => _repeat;
  bool get isActive => _surah != null && _ayah != null;
  bool get isPlaying => _player.playing;
  bool get isLoading => _loading;
  String? get error => _error;
  Duration get position => _position;
  Duration get duration => _duration;

  QuranQari get currentQari => kQuranQaris.firstWhere(
        (q) => q.code == _qariCode,
        orElse: () => kQuranQaris.first,
      );

  static String ayahAudioUrl(int surah, int ayah, String qariCode) {
    final qari = kQuranQaris.firstWhere(
      (q) => q.code == qariCode,
      orElse: () => kQuranQaris.first,
    );
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    return 'https://cdn.equran.id/audio-partial/${qari.folder}/$s$a.mp3';
  }

  Future<void> syncPrefs() async {
    final prefs = await QuranReadingService.getPrefs();
    _qariCode = (prefs['qariCode'] as String?) ?? '05';
    _autoNext = prefs['audioAutoNext'] != false;
    _repeat = prefs['audioRepeat'] == true;
    notifyListeners();
  }

  Future<void> playAyah(int surah, int ayah) async {
    await syncPrefs();
    _surah = surah.clamp(1, 114);
    _ayah = ayah.clamp(1, 286);
    _error = null;
    _loading = true;
    _position = Duration.zero;
    notifyListeners();
    try {
      final url = ayahAudioUrl(_surah!, _ayah!, _qariCode);
      await _player.setUrl(url);
      _loading = false;
      notifyListeners();
      unawaited(_player.play());
    } catch (_) {
      _loading = false;
      _error = 'Audio tidak dapat dimuat. Periksa koneksi internet.';
      notifyListeners();
    }
  }

  Future<void> togglePlayPause() async {
    if (!isActive) return;
    if (_player.playing) {
      await _player.pause();
    } else if (_player.processingState == ProcessingState.completed) {
      await playAyah(_surah!, _ayah!);
    } else {
      await _player.play();
    }
    notifyListeners();
  }

  Future<void> nextAyah() async {
    if (_surah == null || _ayah == null) return;
    final s = _surah!;
    final a = _ayah!;
    final total = _verseCount(s);
    if (a < total) {
      await playAyah(s, a + 1);
    } else if (s < 114) {
      await playAyah(s + 1, 1);
    } else {
      await stop();
    }
  }

  Future<void> previousAyah() async {
    if (_surah == null || _ayah == null) return;
    final s = _surah!;
    final a = _ayah!;
    if (a > 1) {
      await playAyah(s, a - 1);
    } else if (s > 1) {
      await playAyah(s - 1, _verseCount(s - 1));
    }
  }

  Future<void> stop() async {
    await _player.stop();
    _surah = null;
    _ayah = null;
    _loading = false;
    _error = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
  }

  Future<void> _handleCompleted() async {
    if (!isActive) return;
    if (_repeat) {
      await playAyah(_surah!, _ayah!);
      return;
    }
    if (_autoNext) {
      await nextAyah();
    } else {
      notifyListeners();
    }
  }

  int _verseCount(int surah) {
    try {
      return getVerseCount(surah);
    } catch (_) {
      return 7;
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }
}
