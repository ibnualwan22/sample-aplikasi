import 'package:flutter/material.dart';

import '../theme/markaz_theme.dart';

/// Header reader Al-Qur'an ala NU Online, dipakai mode Per Halaman dan
/// mode Per Ayat.
///
/// Palet aplikasi (BUKAN hijau): latar ink, pil emas dengan teks ink,
/// ikon putih. Ikon memakai [GestureDetector] + [Padding] + [Icon] —
/// [IconButton] punya ukuran minimum 48px yang membuat pil terjepit di
/// layar 390px.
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
    this.onJump,
  });

  /// Baris kecil pil, mis. "Halaman 3, Juz 1" atau "Surah 2 • Juz 1".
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
  final VoidCallback? onJump;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: MarkazColors.ink,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            _icon(Icons.arrow_back, 'Kembali', onBack),
            const SizedBox(width: 6),
            Expanded(
              child: GestureDetector(
                onTap: onPillTap,
                child: Container(
                  decoration: BoxDecoration(
                    color: MarkazColors.gold,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              line1,
                              style: const TextStyle(
                                fontSize: 11,
                                color: MarkazColors.ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              line2,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: MarkazColors.ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_drop_down,
                        size: 20,
                        color: MarkazColors.ink,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _icon(Icons.info_outline, 'Info surah', onInfo),
            _icon(
              isDark ? Icons.light_mode : Icons.dark_mode,
              'Ganti tema kertas',
              onToggleDark,
            ),
            _icon(Icons.settings, 'Pengaturan', onSettings),
          ],
        ),
      ),
    );
  }

  Widget _icon(IconData icon, String tooltip, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Tooltip(
        message: tooltip,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 21, color: Colors.white),
        ),
      ),
    );
  }
}
