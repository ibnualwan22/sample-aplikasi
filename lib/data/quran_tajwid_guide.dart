import 'package:qcf_quran_lite/qcf_quran_lite.dart';

/// Satu entri panduan tajwid: hukum dari paket + nama dan definisi singkat
/// Bahasa Indonesia yang ditulis sendiri (definisi Arab lengkap dari paket
/// tetap ditampilkan di detail sebagai "Definisi (Arab)").
class TajwidGuideEntry {
  const TajwidGuideEntry({
    required this.rule,
    required this.namaIndonesia,
    required this.definisiSingkat,
  });

  final TajweedRule rule;
  final String namaIndonesia;
  final String definisiSingkat;
}

/// Nama kelompok (family) dalam Bahasa Indonesia, mengikuti
/// [TajweedFamily] paket.
String tajwidFamilyIndonesia(TajweedFamily family) {
  switch (family) {
    case TajweedFamily.ghunna:
      return 'Gunnah';
    case TajweedFamily.noon:
      return 'Nun sukun & tanwin';
    case TajweedFamily.meem:
      return 'Mim sukun';
    case TajweedFamily.idgham:
      return 'Idgam huruf';
    case TajweedFamily.qalqala:
      return 'Qalqalah';
    case TajweedFamily.tafkhim:
      return 'Tafkhim & tarqiq';
    case TajweedFamily.madd:
      return 'Mad';
    case TajweedFamily.mute:
      return 'Huruf yang tidak dibaca penuh';
  }
}

/// Urutan kelompok di halaman panduan.
const List<TajweedFamily> kTajwidFamilyOrder = [
  TajweedFamily.ghunna,
  TajweedFamily.noon,
  TajweedFamily.meem,
  TajweedFamily.qalqala,
  TajweedFamily.madd,
  TajweedFamily.idgham,
  TajweedFamily.tafkhim,
  TajweedFamily.mute,
];

/// Daftar panduan mengikuti [TajweedRule.values] paket (26 hukum).
/// Nama Indonesia + definisi singkat ditulis sendiri; warna, label Arab,
/// amount, letters, source, dan evidence diambil dari paket.
const List<TajwidGuideEntry> kTajwidGuide = [
  TajwidGuideEntry(
    rule: TajweedRule.ghunna,
    namaIndonesia: 'Gunnah (dengung)',
    definisiSingkat:
        'Nun dan mim yang bertasydid dibaca dengung selama 2 harakat, suara keluar dari hidung.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.ikhfa,
    namaIndonesia: 'Ikhfa hakiki',
    definisiSingkat:
        'Nun sukun atau tanwin bertemu salah satu dari 15 huruf ikhfa, dibaca samar di antara izhar dan idgam dengan dengung 2 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamGhunna,
    namaIndonesia: 'Idgam bigunnah',
    definisiSingkat:
        'Nun sukun atau tanwin bertemu huruf ي ن م و, lalu dilebur ke huruf itu dengan dengung 2 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamNoGhunna,
    namaIndonesia: 'Idgam bilagunnah',
    definisiSingkat:
        'Nun sukun atau tanwin bertemu lam atau ra, lalu dilebur tanpa dengung.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.iqlab,
    namaIndonesia: 'Iqlab',
    definisiSingkat:
        'Nun sukun atau tanwin bertemu ba, lalu berubah menjadi mim yang disamarkan dengan dengung 2 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.ikhfaShafawi,
    namaIndonesia: 'Ikhfa syafawi',
    definisiSingkat:
        'Mim sukun bertemu ba, dibaca samar dengan dengung 2 harakat dan kedua bibir tidak menutup rapat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamShafawi,
    namaIndonesia: 'Idgam syafawi',
    definisiSingkat:
        'Mim sukun bertemu mim, lalu mim pertama dilebur ke mim kedua dengan dengung 2 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.qalqala,
    namaIndonesia: 'Qalqalah',
    definisiSingkat:
        'Huruf قطب جد (ق ط ب ج د) yang sukun dibaca dengan pantulan; lebih jelas saat waqaf.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddNatural,
    namaIndonesia: 'Mad tabii',
    definisiSingkat:
        'Huruf mad tanpa hamzah dan tanpa sukun sesudahnya, dibaca 2 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddMuttasil,
    namaIndonesia: 'Mad wajib muttasil',
    definisiSingkat:
        'Huruf mad bertemu hamzah dalam satu kata, wajib dibaca 4 atau 5 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddMunfasil,
    namaIndonesia: 'Mad jaiz munfasil',
    definisiSingkat:
        'Huruf mad di akhir kata bertemu hamzah di awal kata berikutnya, boleh dibaca 4 atau 5 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddLazim,
    namaIndonesia: 'Mad lazim',
    definisiSingkat:
        'Huruf mad bertemu sukun asli atau huruf bertasydid, wajib dibaca 6 harakat.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddBadal,
    namaIndonesia: 'Mad badal',
    definisiSingkat:
        'Hamzah bertemu huruf mad, dibaca 2 harakat seperti pada آمَنُوا.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddSila,
    namaIndonesia: 'Mad silah',
    definisiSingkat:
        'Ha damir di antara dua huruf berharakat disambung dengan waw atau ya kecil; 2 harakat, atau 4–5 bila bertemu hamzah.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddArid,
    namaIndonesia: 'Mad arid lissukun',
    definisiSingkat:
        'Huruf mad bertemu huruf yang disukunkan karena waqaf, dibaca 2, 4, atau 6 harakat saat berhenti.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.hamzatWasl,
    namaIndonesia: 'Hamzah wasal',
    definisiSingkat:
        'Hamzah yang dibaca saat memulai bacaan dan gugur saat disambung dengan kata sebelumnya.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.lamShamsiyya,
    namaIndonesia: 'Lam syamsiah',
    definisiSingkat:
        'Lam pada ال tidak dibaca dan huruf sesudahnya dibaca bertasydid.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.silent,
    namaIndonesia: 'Alif zaidah',
    definisiSingkat:
        'Alif tambahan pada tulisan yang tidak dibaca saat wasal dan dibaca saat waqaf.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamMutamathilayn,
    namaIndonesia: 'Idgam mutamasilain',
    definisiSingkat:
        'Dua huruf yang sama makhraj dan sifatnya, yang pertama sukun, dilebur menjadi satu huruf bertasydid.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamMutajanisayn,
    namaIndonesia: 'Idgam mutajanisain',
    definisiSingkat:
        'Dua huruf yang sama makhrajnya tapi beda sifatnya, yang pertama sukun, dilebur ke huruf kedua.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.idghamMutaqaribayn,
    namaIndonesia: 'Idgam mutaqaribain',
    definisiSingkat:
        'Dua huruf yang berdekatan makhrajnya, yang pertama sukun, dilebur ke huruf kedua.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.maddLeen,
    namaIndonesia: 'Mad lin',
    definisiSingkat:
        'Waw atau ya sukun yang didahului fathah, dibaca 2, 4, atau 6 harakat saat waqaf.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.tafkhim,
    namaIndonesia: 'Tafkhim',
    definisiSingkat:
        'Huruf isti’la (خص ضغط قظ) dibaca tebal; yang paling tebal adalah huruf itbaq (ص ض ط ظ).',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.raMufakhkhama,
    namaIndonesia: 'Ra tafkhim (tebal)',
    definisiSingkat:
        'Ra dibaca tebal bila berharakat fathah atau dammah, atau sukun sesudah fathah atau dammah.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.raMuraqqaqa,
    namaIndonesia: 'Ra tarqiq (tipis)',
    definisiSingkat:
        'Ra dibaca tipis bila berharakat kasrah, atau sukun sesudah kasrah asli.',
  ),
  TajwidGuideEntry(
    rule: TajweedRule.lamJalala,
    namaIndonesia: 'Lam lafzul jalalah tebal',
    definisiSingkat:
        'Lam pada lafaz الله dibaca tebal bila didahului fathah atau dammah, dan tipis bila didahului kasrah.',
  ),
];
