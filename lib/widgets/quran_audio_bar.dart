import 'package:flutter/material.dart';

import '../data/quran_pages.dart';
import '../services/quran_audio_service.dart';
import '../theme/markaz_theme.dart';

/// Mini player bar di bagian bawah layar baca Al-Qur'an saat audio aktif.
class QuranAudioBar extends StatelessWidget {
  const QuranAudioBar({super.key, this.isDark = false});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final audio = QuranAudioService.instance;
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        if (!audio.isActive) return const SizedBox.shrink();
        final surah = audio.currentSurah!;
        final ayah = audio.currentAyah!;
        final durMs = audio.duration.inMilliseconds;
        final posMs = audio.position.inMilliseconds;
        final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
        final bg = isDark ? const Color(0xFF1D1B18) : MarkazColors.ink;
        return Material(
          color: bg,
          elevation: 6,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: audio.isLoading ? null : progress,
                  minHeight: 2.5,
                  color: MarkazColors.gold,
                  backgroundColor: Colors.white12,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'QS. ${surahNamesLatin[surah]} : $ayah',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              audio.error ?? audio.currentQari.name,
                              style: TextStyle(
                                color: audio.error != null
                                    ? const Color(0xFFFCA5A5)
                                    : Colors.white70,
                                fontSize: 11,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Ayat sebelumnya',
                        icon: const Icon(Icons.skip_previous_rounded,
                            color: Colors.white),
                        onPressed: audio.previousAyah,
                      ),
                      IconButton(
                        tooltip: audio.isPlaying ? 'Jeda' : 'Putar',
                        icon: Icon(
                          audio.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          color: MarkazColors.gold,
                          size: 32,
                        ),
                        onPressed: audio.togglePlayPause,
                      ),
                      IconButton(
                        tooltip: 'Ayat berikutnya',
                        icon: const Icon(Icons.skip_next_rounded,
                            color: Colors.white),
                        onPressed: audio.nextAyah,
                      ),
                      IconButton(
                        tooltip: 'Tutup pemutar',
                        icon: const Icon(Icons.close,
                            color: Colors.white70, size: 20),
                        onPressed: audio.stop,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
