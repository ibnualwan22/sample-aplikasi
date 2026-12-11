import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum FeatureGuideId {
  whatsNew,
  home,
  prayerSchedule,
  quran,
  calendar,
  ujianUsbui,
  settings,
}

class FeatureGuideStep {
  const FeatureGuideStep({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;
}

class FeatureGuideContent {
  const FeatureGuideContent({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.steps,
  });

  final FeatureGuideId id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<FeatureGuideStep> steps;
}

class FeatureGuideService {
  FeatureGuideService._();

  static const String keyPrefix = 'feature_guide_seen_v2_';

  static String storageKey(FeatureGuideId id) => '$keyPrefix${id.name}';

  static final Set<FeatureGuideId> _inFlight = <FeatureGuideId>{};

  static const Map<FeatureGuideId, FeatureGuideContent> guides =
      <FeatureGuideId, FeatureGuideContent>{
    FeatureGuideId.whatsNew: FeatureGuideContent(
      id: FeatureGuideId.whatsNew,
      title: 'Pembaruan Aplikasi Terbaru',
      subtitle:
          'Berikut fitur baru dan hal penting yang perlu Anda atur agar aplikasi berjalan optimal:',
      icon: Icons.auto_awesome_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Pengingat Salat 5 Waktu & Audio Adzan',
          description:
              'Izinkan Notifikasi dan Alarm Tepat Waktu saat diminta. Anda bisa mengatur tiap waktu salat langsung dari ikon lonceng di Jadwal Salat.',
        ),
        FeatureGuideStep(
          title: 'Kustomisasi Pintasan Beranda',
          description:
              'Ketuk tombol "Atur" di Beranda untuk memilih dan mengurutkan pintasan menu SIAKAD favorit di bawah 4 menu utama.',
        ),
        FeatureGuideStep(
          title: 'Kalender Agenda Duf\'ah Ini',
          description:
              'Semua kegiatan periode tanggal 7 hingga 6 bulan berikutnya kini tampil langsung di bawah kalender dengan penanda warna.',
        ),
        FeatureGuideStep(
          title: 'Ujian Usbu\'i & Review Jawaban',
          description:
              'Gunakan token angka dari pengawas, ikuti mode kunci layar ujian, lanjutkan sesi bila diizinkan pengajar, dan lihat Review Jawaban saat dibuka.',
        ),
        FeatureGuideStep(
          title: 'Al-Qur\'an Lebih Lengkap',
          description:
              'Nikmati mode baca Per Halaman, Per Ayat, Mushaf Asli, audio murottal, Panduan Tajwid, serta Bagikan Kutipan Ayat.',
        ),
      ],
    ),
    FeatureGuideId.home: FeatureGuideContent(
      id: FeatureGuideId.home,
      title: 'Panduan Beranda Baru',
      subtitle: 'Atur pintasan menu SIAKAD dan lokasi jadwal salat dari sini:',
      icon: Icons.home_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Atur Pintasan Menu',
          description:
              'Ketuk tombol "Atur" di sebelah judul "Ibadah & layanan" untuk menambah, menghapus, dan mengurutkan pintasan menu SIAKAD (4 menu utama tetap di atas).',
        ),
        FeatureGuideStep(
          title: 'Lokasi & Jadwal Salat',
          description:
              'Ketuk nama kota di bawah kartu waktu salat jika ingin menyesuaikan lokasi perhitungan waktu salat dan pengingat adzan.',
        ),
        FeatureGuideStep(
          title: 'Lonceng Pengumuman',
          description:
              'Ketuk ikon lonceng di kanan atas untuk membuka daftar pengumuman SIAKAD terbaru beserta notifikasinya.',
        ),
      ],
    ),
    FeatureGuideId.prayerSchedule: FeatureGuideContent(
      id: FeatureGuideId.prayerSchedule,
      title: 'Panduan Jadwal Salat & Adzan',
      subtitle: 'Pengingat 10 menit sebelum salat & audio adzan khusus 5 waktu:',
      icon: Icons.notifications_active_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Atur Pengingat per Waktu Salat',
          description:
              'Ketuk ikon lonceng pada Subuh, Zuhur, Ashar, Maghrib, atau Isya untuk menyalakan/mematikan pengingat 10 menit dan suara adzan.',
        ),
        FeatureGuideStep(
          title: 'Aktifkan Izin Notifikasi & Alarm',
          description:
              'Pastikan izin notifikasi dan alarm tepat waktu aktif agar pengingat dan suara adzan muncul tepat saat waktunya.',
        ),
        FeatureGuideStep(
          title: 'Imsak, Terbit & Dhuha',
          description:
              'Ketiganya tetap ditampilkan sebagai informasi jadwal harian, namun pengingat dan adzan hanya aktif untuk salat 5 waktu.',
        ),
      ],
    ),
    FeatureGuideId.quran: FeatureGuideContent(
      id: FeatureGuideId.quran,
      title: 'Panduan Al-Qur\'an Baru',
      subtitle: 'Beberapa fitur membaca dan belajar yang kini tersedia:',
      icon: Icons.menu_book_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Pilih Mode Baca',
          description:
              'Ketuk surah atau juz untuk memilih mode Per Halaman (tajwid berwarna), Per Ayat + Terjemahan, atau Mushaf Asli 608 halaman.',
        ),
        FeatureGuideStep(
          title: 'Audio, Penanda & Bagikan Ayat',
          description:
              'Di halaman baca, ketuk ayat untuk memutar audio murottal, menyimpan penanda terakhir baca, atau membagikan kutipan ayat bergambar.',
        ),
        FeatureGuideStep(
          title: 'Panduan Tajwid & Unduh Offline',
          description:
              'Gunakan tombol "Panduan Tajwid" untuk belajar hukum bacaan, dan "Unduh" untuk menyimpan mushaf agar bisa dibaca offline.',
        ),
      ],
    ),
    FeatureGuideId.calendar: FeatureGuideContent(
      id: FeatureGuideId.calendar,
      title: 'Panduan Kalender Duf\'ah Ini',
      subtitle: 'Cara membaca jadwal kegiatan pada periode aktif:',
      icon: Icons.calendar_month_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Periode Tanggal 7 s/d 6',
          description:
              'Kalender menyorot lebih terang rentang periode Duf\'ah berjalan (tanggal 7 awal periode hingga tanggal 6 bulan berikutnya).',
        ),
        FeatureGuideStep(
          title: 'Daftar Langsung di Bawah Kalender',
          description:
              'Semua kegiatan dan jamnya pada "Agenda Duf\'ah Ini" langsung muncul berurutan. Ketuk tanggal di kalender untuk menyorot agenda tanggal tersebut.',
        ),
        FeatureGuideStep(
          title: 'Penanda Agenda Terlewat',
          description:
              'Kegiatan yang tanggal atau jamnya sudah lewat otomatis berwarna abu-abu agar kegiatan mendatang lebih mudah terlihat.',
        ),
      ],
    ),
    FeatureGuideId.ujianUsbui: FeatureGuideContent(
      id: FeatureGuideId.ujianUsbui,
      title: 'Panduan Ujian Usbu\'i',
      subtitle: 'Hal yang perlu diperhatikan sebelum memulai ujian di aplikasi:',
      icon: Icons.quiz_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Masukkan Token Angka',
          description:
              'Ketuk "Mulai ujian" lalu masukkan token angka dari pengawas. Kolom token kini memakai keyboard angka agar lebih cepat.',
        ),
        FeatureGuideStep(
          title: 'Tetap di Layar Ujian (Mode Terkunci)',
          description:
              'Jangan berpindah aplikasi, membuka notifikasi, atau menekan tombol keluar selama ujian. Jawaban otomatis tersimpan secara berkala.',
        ),
        FeatureGuideStep(
          title: 'Melanjutkan Sesi yang Terputus',
          description:
              'Bila terkeluar, minta pengajar menekan "Lanjutkan" di SIAKAD terlebih dahulu lalu ketuk "Lanjutkan ujian" untuk melanjutkan tanpa mengacak ulang soal.',
        ),
        FeatureGuideStep(
          title: 'Evaluasi lewat Review Jawaban',
          description:
              'Jika paket ujian membuka mode review, ketuk "Review jawaban" untuk melihat kunci, jawaban Anda, serta poin tiap soal.',
        ),
      ],
    ),
    FeatureGuideId.settings: FeatureGuideContent(
      id: FeatureGuideId.settings,
      title: 'Panduan Pengaturan & Akun',
      subtitle: 'Pengaturan baru yang bisa Anda periksa dari halaman ini:',
      icon: Icons.tune_rounded,
      steps: [
        FeatureGuideStep(
          title: 'Pengingat Salat & Adzan',
          description:
              'Ketuk menu "Pengingat Salat & Adzan" untuk melihat status izin notifikasi & alarm, mengatur saklar pengingat, dan menguji audio adzan.',
        ),
        FeatureGuideStep(
          title: 'Notifikasi Pengumuman SIAKAD',
          description:
              'Setelah masuk akun SIAKAD, pastikan izin notifikasi aktif agar pengumuman dari pengurus langsung masuk ke perangkat Anda.',
        ),
      ],
    ),
  };

  static FeatureGuideContent contentFor(FeatureGuideId id) => guides[id]!;

  static Future<bool> hasSeen(
    FeatureGuideId id, {
    SharedPreferences? prefs,
  }) async {
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      return store.getBool(storageKey(id)) == true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> markSeen(
    FeatureGuideId id, {
    SharedPreferences? prefs,
  }) async {
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      await store.setBool(storageKey(id), true);
    } catch (_) {}
  }

  static Future<void> markAllSeen({SharedPreferences? prefs}) async {
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      for (final id in FeatureGuideId.values) {
        await store.setBool(storageKey(id), true);
      }
    } catch (_) {}
  }

  /// Tandai & kembalikan `true` hanya sekali pada kunjungan pertama yang belum
  /// pernah melihat panduan [id]. Aman dipanggil dari `initState` / callback
  /// karena mencegah panggilan ganda paralel dan menangani SharedPreferences
  /// yang belum siap.
  static Future<bool> claimFirstView(
    FeatureGuideId id, {
    SharedPreferences? prefs,
  }) async {
    if (_inFlight.contains(id)) return false;
    _inFlight.add(id);
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      final key = storageKey(id);
      if (store.getBool(key) == true) return false;
      await store.setBool(key, true);
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight.remove(id);
    }
  }
}
