import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/markaz_theme.dart';

/// Header reader Al-Qur'an, dipakai mode Per Halaman dan mode Per Ayat.
///
/// Palet aplikasi: latar ink, pil emas untuk lompat halaman/surah,
/// ikon aksi putih yang tertata rapi dengan area sentuh konsisten.
class QuranReaderHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const QuranReaderHeader({
    super.key,
    required this.line1,
    required this.line2,
    required this.isDark,
    required this.onBack,
    required this.onPillTap,
    required this.onInfo,
    required this.onToggleDark,
    required this.onSettings,
    this.onFontSize,
    this.onFullscreen,
    this.onJump,
  });

  /// Baris kecil pil, mis. "Hal. 3 • Juz 1" atau "Surah 2 • Juz 1".
  final String line1;

  /// Baris tebal pil, mis. "Al-Baqarah".
  final String line2;

  final bool isDark;
  final VoidCallback onBack;
  final VoidCallback onPillTap;
  final VoidCallback onInfo;
  final VoidCallback onToggleDark;
  final VoidCallback onSettings;
  final VoidCallback? onFontSize;
  final VoidCallback? onFullscreen;
  final VoidCallback? onJump;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: MarkazColors.ink,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: preferredSize.height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _iconButton(Icons.arrow_back_rounded, 'Kembali', onBack,
                      width: 36),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Material(
                      color: MarkazColors.gold,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onPillTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      line1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        height: 1.2,
                                        fontWeight: FontWeight.w500,
                                        color: MarkazColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      line2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700,
                                        color: MarkazColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: MarkazColors.ink,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (onFontSize != null)
                    _iconButton(
                      Icons.text_fields_rounded,
                      'Ukuran huruf',
                      onFontSize!,
                    ),
                  _iconButton(Icons.info_outline_rounded, 'Info surah', onInfo),
                  if (onFullscreen != null)
                    _iconButton(
                      Icons.fullscreen_rounded,
                      'Layar penuh',
                      onFullscreen!,
                    ),
                  _iconButton(
                    isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    'Ganti tema kertas',
                    onToggleDark,
                  ),
                  _iconButton(
                      Icons.settings_rounded, 'Pengaturan', onSettings),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconButton(
    IconData icon,
    String tooltip,
    VoidCallback onTap, {
    double width = 33,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: 38,
            child: Center(
              child: Icon(icon, size: 20, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
