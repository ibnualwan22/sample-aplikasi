import 'package:flutter/material.dart';

import '../siakad/api.dart';
import '../siakad/features.dart';
import '../theme/markaz_theme.dart';
import '../widgets/prayer_reminder_card.dart';
import 'about_screen.dart';
import 'references_screen.dart';

/// Halaman Akun & Setelan: profil ringkas santri (bila masuk), aksi
/// masuk SIAKAD (bila tamu), serta menu Referensi dan Tentang Aplikasi.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.me,
    this.api,
    this.onRefresh,
    this.onLogout,
    this.onLoginTap,
  });

  final Json? me;
  final SantriApi? api;
  final Future<void> Function()? onRefresh;
  final Future<void> Function()? onLogout;
  final VoidCallback? onLoginTap;

  @override
  Widget build(BuildContext context) {
    final user = obj(me?['santri']);
    final signedIn = me != null && user.isNotEmpty && api != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: signedIn
          ? FeaturePage(
              key: ValueKey('akun:${val(user['id'])}'),
              name: 'Akun',
              me: me!,
              api: api!,
              onChanged: onRefresh ?? () async {},
              onLogout: onLogout,
              footer: [
                const SizedBox(height: 16),
                const Divider(color: MarkazColors.line),
                const SizedBox(height: 8),
                ..._appInfoItems(context, horizontalMargin: 0),
              ],
            )
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [
                if (onLoginTap != null)
                  Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    color: MarkazColors.tint,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: MarkazColors.gold,
                        child: const Icon(Icons.school_rounded,
                            color: MarkazColors.ink),
                      ),
                      title: const Text('Masuk SIAKAD',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text(
                          'Masuk dengan Nomor Induk Santri untuk melihat data akun, kelas, dan layanan.'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onLoginTap,
                    ),
                  ),
                ..._appInfoItems(context),
              ],
            ),
    );
  }

  List<Widget> _appInfoItems(BuildContext context,
      {double horizontalMargin = 16}) {
    void open(Widget page) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    }

    return [
      _menuTile(
        horizontalMargin: horizontalMargin,
        icon: Icons.notifications_active_rounded,
        title: 'Pengingat Salat & Adzan',
        subtitle:
            'Notifikasi 10 menit sebelum salat dan audio adzan 5 waktu',
        onTap: () => showPrayerReminderSettingsSheet(context),
      ),
      _menuTile(
        horizontalMargin: horizontalMargin,
        icon: Icons.menu_book_rounded,
        title: 'Referensi',
        subtitle:
            "Sumber data waktu salat, Al-Qur'an, tafsir, dan arah kiblat",
        onTap: () => open(const ReferencesScreen()),
      ),
      _menuTile(
        horizontalMargin: horizontalMargin,
        icon: Icons.info_rounded,
        title: 'Tentang Aplikasi',
        subtitle: 'Pengembang aplikasi dan versi',
        onTap: () => open(const AboutScreen()),
      ),
    ];
  }

  Widget _menuTile({
    required double horizontalMargin,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: horizontalMargin, vertical: 6),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: MarkazColors.tint,
          child: Icon(icon, color: MarkazColors.ink),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
