part of 'features.dart';

/// Format angka ke Rupiah, mis. "Rp 1.250.000".
String _rp(dynamic v) {
  final n = v is num ? v : (v == null ? null : num.tryParse(v.toString()));
  if (n == null) return '—';
  return 'Rp ${NumberFormat('id-ID').format(n)}';
}

/// Harga program (angka) dari `programTersedia`, null bila tak ada.
int? _hargaProgram(Json p) {
  final h = p['harga'];
  final n = h is num ? h : (h == null ? null : num.tryParse(h.toString()));
  return n?.round();
}

/// Nama dufah ala website: angka pertama < 80 ditambah 80
/// (PPDB "Duf'ah 15" → tampil "Duf'ah 95").
String adjustDufahName(String name) {
  if (name.isEmpty || name == 'Belum Ditentukan') return name;
  return name.replaceFirstMapped(RegExp(r'\d+'), (m) {
    final n = int.tryParse(m.group(0)!);
    if (n == null) return m.group(0)!;
    return (n < 80 ? n + 80 : n).toString();
  });
}

/// Lembaga santri dari Program.kategori (mengikuti Siakad src/lib/lembaga.ts):
/// TURATS → Markaz Turats, HUFADZ → Markaz Hufadz, lainnya (REGULER/null)
/// → Markaz Arabiyah.
String lembagaLabel(String? kategori) {
  if (kategori == 'TURATS') return 'Markaz Turats';
  if (kategori == 'HUFADZ') return 'Markaz Hufadz';
  return 'Markaz Arabiyah';
}

/// Nama periode dalam istilah lembaganya. Nomor berjalan mengikuti Duf'ah:
/// Marhalah = Duf'ah − 89, Nukhbah = Duf'ah − 93 (acuan Bawwabah 94/5/1;
/// ketiga lembaga naik bersama, jadi selisihnya tetap).
String lembagaPeriodeLabel(String? kategori, int dufahNum) {
  if (kategori == 'TURATS') return 'Marhalah ${dufahNum - 89}';
  if (kategori == 'HUFADZ') return 'Nukhbah ${dufahNum - 93}';
  return "Duf'ah $dufahNum";
}

/// Normalisasi kategori lembaga program untuk filter Daftar Ulang.
String _normalizeProgramCategory(dynamic raw) {
  final s = (raw?.toString() ?? '').trim().toUpperCase();
  if (s.isEmpty) return 'REGULER';
  return s;
}

String _programCategoryLabel(String kat) {
  switch (kat) {
    case 'ALL':
      return 'Semua';
    case 'REGULER':
      return 'Reguler';
    case 'TURATS':
    case 'TUROTS':
      return 'Turats';
    case 'HUFADZ':
      return 'Hufadz';
    default:
      return kat[0] + kat.substring(1).toLowerCase();
  }
}

/// Hitung mode & nominal daftar ulang (KLAIM / KEKURANGAN / PENUH) selaras
/// dengan logika portal web `daftar-ulang/page.tsx`.
({
  String mode,
  int requiredBulan,
  int kekuranganBulan,
  int tarifPerBulan,
  int nominalTanpaAtribut,
  int nominalDenganAtribut,
}) _resolveDaftarUlangPricing(Json p, int sisaKuotaTarget, bool klaimFlag) {
  final rawDurasi = p['requiredBulan'] ?? p['durasiBulan'];
  final int requiredBulan = rawDurasi is num
      ? rawDurasi.toInt().clamp(1, 100)
      : (int.tryParse(val(p['durasiBulanFormatted'])
                  .replaceAll(RegExp(r'\D'), '')) ??
              1)
          .clamp(1, 100);
  final apiMode = p['mode']?.toString();
  if (apiMode != null &&
      p['nominalTanpaAtribut'] is num &&
      p['nominalDenganAtribut'] is num) {
    return (
      mode: apiMode,
      requiredBulan: requiredBulan,
      kekuranganBulan: (p['kekuranganBulan'] as num?)?.toInt() ??
          (requiredBulan - sisaKuotaTarget).clamp(0, requiredBulan),
      tarifPerBulan: (p['tarifPerBulan'] as num?)?.toInt() ?? 1100000,
      nominalTanpaAtribut: (p['nominalTanpaAtribut'] as num).toInt(),
      nominalDenganAtribut: (p['nominalDenganAtribut'] as num).toInt(),
    );
  }
  final kat = _normalizeProgramCategory(p['kategoriProgram']);
  final isReguler = kat == 'REGULER' ||
      val(p['nama']).toLowerCase().contains('akbarnas');
  final harga = _hargaProgram(p) ?? 0;
  final tarifPerBulan = isReguler
      ? 1100000
      : ((harga - 100000).clamp(0, 1 << 30) / requiredBulan).round();

  if (sisaKuotaTarget >= requiredBulan || (sisaKuotaTarget == 0 && klaimFlag)) {
    return (
      mode: 'KLAIM',
      requiredBulan: requiredBulan,
      kekuranganBulan: 0,
      tarifPerBulan: tarifPerBulan,
      nominalTanpaAtribut: 0,
      nominalDenganAtribut: 0,
    );
  }
  if (sisaKuotaTarget > 0) {
    final kurang = requiredBulan - sisaKuotaTarget;
    final base = kurang * tarifPerBulan;
    return (
      mode: 'KEKURANGAN',
      requiredBulan: requiredBulan,
      kekuranganBulan: kurang,
      tarifPerBulan: tarifPerBulan,
      nominalTanpaAtribut: base,
      nominalDenganAtribut: base + 100000,
    );
  }
  return (
    mode: 'PENUH',
    requiredBulan: requiredBulan,
    kekuranganBulan: requiredBulan,
    tarifPerBulan: tarifPerBulan,
    nominalTanpaAtribut: (harga - 100000).clamp(0, 1 << 30),
    nominalDenganAtribut: harga.clamp(0, 1 << 30),
  );
}

/// Angka pertama dari nama periode ("Duf'ah 95" → 95), null bila tak ada.
int? dufahNum(String? name) {
  if (name == null) return null;
  final m = RegExp(r'\d+').firstMatch(name);
  return m == null ? null : int.tryParse(m.group(0)!);
}

extension _Services on _Page {
  Future<void> permit() async {
    if (history.isEmpty) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ServiceRequestForm(
                  permit: true,
                  ownerId: val(history.first['id']),
                  searchPeople: (query) async =>
                      rows(await get('/api/public/perizinan'))
                          .where((s) => fields(s, ['nama', 'sakan'])
                              .toLowerCase()
                              .contains(query.toLowerCase()))
                          .toList(),
                  onSubmit: (body) => send('me/perizinan', body),
                )));
  }

  Future<void> selfie(Json p) async {
    final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 75,
        maxWidth: 1100);
    if (photo == null) return;
    await send('me/perizinan/selfie', {
      'perizinanId': p['id'],
      'image':
          'data:image/jpeg;base64,${base64Encode(await photo.readAsBytes())}'
    });
  }

  Future<void> vote(Json s, Json p) async {
    if (await confirm('Kirim suara?',
        'Paslon ${p['nomorUrut']} · Pilihan yang terkirim tidak dapat diganti.'))
      await send('$election/vote', {'sesiId': s['id'], 'paslonId': p['id']});
  }

  /// Buka satu pengumuman: tandai dibaca di server, turunkan badge bel,
  /// lalu tampilkan isi lengkap + tautannya (bila tautan eksternal).
  /// Optimistis: warna + badge diubah LANGSUNG, jangan tunggu server —
  /// di koneksi lambat konfirmasi POST telat/gagal diam-diam sehingga
  /// warna baru berubah setelah refresh. Bila POST gagal, kembalikan
  /// tampilan belum dibaca.
  ///
  /// PENTING: status dibaca ditulis ke data MENTAH (data['items']), BUKAN
  /// ke salinan rows() — rows() menyalin tiap Map (obj = Map.from), jadi
  /// mengubah salinan hilang begitu daftar di-build ulang (itulah kenapa
  /// warna baru berubah setelah refresh). Mengubah data mentah membuat
  /// salinan berikutnya ikut membawa status dibaca.
  Future<void> _openPengumuman(Json p) async {
    if (p['sudahDibaca'] != true) {
      final id = val(p['id']);
      // Entri mentah yang sama di data['items'] (bila ada).
      Map? raw;
      final items = data['items'];
      if (items is List) {
        for (final e in items) {
          if (e is Map && val(e['id']) == id) {
            raw = e;
            break;
          }
        }
      }
      void setRead(bool read) {
        if (raw != null) raw['sudahDibaca'] = read;
        p['sudahDibaca'] = read;
        final belum = data['jumlahBelumDibaca'];
        if (belum is num) {
          data['jumlahBelumDibaca'] =
              (belum + (read ? -1 : 1)).clamp(0, 1 << 30);
        }
      }

      if (mounted) {
        updateView(() {
          setRead(true);
          SantriPush.unreadCount.value =
              (SantriPush.unreadCount.value - 1).clamp(0, 1 << 30);
        });
      } else {
        setRead(true);
      }
      try {
        await get(
            'pengumuman/${Uri.encodeComponent(id)}/baca',
            method: 'POST');
      } catch (_) {
        if (mounted) {
          updateView(() {
            setRead(false);
            SantriPush.unreadCount.value =
                SantriPush.unreadCount.value + 1;
          });
        } else {
          setRead(false);
        }
      }
    }
    if (!mounted) return;
    final tautan = val(p['tautan']);
    await detailSheet(val(p['judul']), [
      tile(val(p['pengirimLabel']), date(p['dibuatAt'])),
      Text(val(p['isi'])),
      if (tautan.startsWith('https://'))
        action('Buka tautan', () => external(tautan),
            icon: Icons.open_in_new),
    ]);
  }

  List<Widget> services() {
    switch (name) {
      case 'Perizinan':
        final permits = rows(currentPeriod['perizinan'])
          ..sort((a, b) =>
              val(b['tanggalMulai']).compareTo(val(a['tanggalMulai'])));
        final active = permits
            .where((p) => ['AKTIF', 'MENUNGGU'].contains(permitStatus(p)))
            .length;
        final visible = permits
            .where((p) =>
                recordFilter == 'Semua' ||
                (recordFilter == 'Aktif / menunggu'
                    ? ['AKTIF', 'MENUNGGU'].contains(permitStatus(p))
                    : !['AKTIF', 'MENUNGGU'].contains(permitStatus(p))))
            .toList();
        return [
          if (history.isNotEmpty) periodPicker(),
          statistics(
              [('Total izin', permits.length), ('Aktif / menunggu', active)]),
          filters(['Semua', 'Aktif / menunggu', 'Riwayat']),
          if (history.isNotEmpty)
            primary('Ajukan izin', permit, icon: Icons.add),
          if (permits.isEmpty)
            const MarkazState(
                title: 'Belum ada riwayat izin',
                message: 'Pengajuan dan status izin Anda akan tampil di sini.'),
          if (permits.isNotEmpty && visible.isEmpty)
            const Text('Tidak ada izin pada pilihan ini.'),
          for (final p in visible)
            panel(readable(p['tipeIzin']), [
              Align(
                  alignment: Alignment.centerLeft,
                  child: badge(permitStatus(p))),
              tile(p['alasan'], date(p['tanggalMulai'])),
              tile('Nomor tasrih', p['nomorTasrih']),
              if (p['grupTasrihId'] != null)
                action('Lihat tasrih', () async {
                  final d = await get(
                      '/api/public/perizinan/tasrih/${p['grupTasrihId']}');
                  if (mounted)
                    await detailSheet('Tasrih ${val(d['nomorTasrih'])}', [
                      badge(d['statusIzin']),
                      tile(readable(d['tipeIzin']), d['alasan']),
                      tile('Mulai', date(d['tanggalMulai'])),
                      section('Pemohon'),
                      for (final r in rows(d['records']))
                        tile(obj(obj(r['riwayat'])['santri'])['nama'],
                            r['sakan']),
                    ]);
                }),
              if (p['tanggalKembali'] != null)
                tile('Kembali', date(p['tanggalKembali'])),
              if (permitStatus(p) == 'AKTIF' &&
                  ['KELUAR_PARE', 'BERHARI_HARI'].contains(p['tipeIzin']) &&
                  p['selfieAt'] == null)
                action('Konfirmasi kembali dengan selfie', () => selfie(p),
                    icon: Icons.camera_alt_outlined)
            ])
        ];
      case 'Check out':
        final p = obj(data['pengajuan']);
        return [
          if (p.isEmpty)
            panel(
                'Belum ada pengajuan',
                [
                  const Text(
                      'Isi alasan check out untuk memulai proses persetujuan.')
                ],
                tinted: true),
          if (p.isNotEmpty)
            panel('Pengajuan Anda', [Text(val(p['alasan']))],
                badge: badge(p['status']), tinted: true),
          if (rows(p['approvals']).isNotEmpty) section('Tahapan persetujuan'),
          for (final a in rows(p['approvals']))
            panel(
                val(a['role'] ?? obj(a['user'])['nama']),
                [
                  if (a['catatan'] != null) Text(val(a['catatan'])),
                ],
                badge: badge(a['status'])),
          if (p.isEmpty || p['status'] == 'DIBATALKAN')
            primary('Ajukan check out', () async {
              final v = await ask('Alasan check out');
              if (v != null && await confirm('Ajukan check out?', v))
                await send(endpoint, {'alasan': v});
            })
        ];
      case 'WhatsApp AI':
        return [
          panel(
              data['terhubung'] == true
                  ? 'Nomor terhubung'
                  : 'Nomor belum terhubung',
              [Text(val(data['noWaMasked']))],
              tinted: true),
          primary('Verifikasi nomor WhatsApp', () async {
            final n = await ask('Nomor WhatsApp', hint: '08…');
            if (n == null) return;
            final d = await get('me/no-wa/request', body: {'noWa': n});
            final code = await ask(val(d['message']), hint: 'Kode enam digit');
            if (code != null)
              await send('me/no-wa/verify', {'noWa': n, 'otp': code});
          })
        ];
      case 'Daftar ulang':
        final p = obj(obj(data['data'])['pending']);
        if (p.isNotEmpty)
          return [
            panel(
                'Tagihan daftar ulang',
                [
                  Text(_rp(p['totalTagihan']),
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text('No. kwitansi ${val(p['noKwitansi'])}'),
                ],
                badge: badge('Menunggu verifikasi'),
                tinted: true),
            tile('Program', obj(p['program'])['nama']),
            if (obj(p['dufah']).isNotEmpty)
              tile('Dufah', obj(p['dufah'])['nama']),
            if (p['kodeUnik'] != null) ...[
              tile('Kode unik', '+${p['kodeUnik']}'),
              tile('Catatan',
                  'Transfer tepat hingga 3 digit terakhir agar otomatis terbaca oleh admin.'),
            ],
            tile('Tujuan pembayaran',
                'BANK BRI a.n Markaz Arabiyah · 0555-01-001108-569'),
            action('Salin No. Kwitansi', () async {
              await Clipboard.setData(
                  ClipboardData(text: val(p['noKwitansi'])));
              if (mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No. Kwitansi disalin.')));
            }, icon: Icons.copy_rounded),
            action('Salin No. Rekening', () async {
              await Clipboard.setData(
                  const ClipboardData(text: '055501001108569'));
              if (mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No. Rekening disalin.')));
            }, icon: Icons.copy_rounded),
            action(
                'Konfirmasi via WhatsApp Admin',
                () => external(
                    'https://wa.me/6281212887788?text=Assalamualaikum%20Admin,%20saya%20sudah%20transfer%20daftar%20ulang.'),
                icon: Icons.chat_rounded),
            action('Batalkan tagihan', () async {
              if (await confirm('Batalkan tagihan?', val(p['noKwitansi'])))
                await send(endpoint, {}, method: 'DELETE');
            })
          ];
        final allPrograms = rows(obj(extra['meta'])['programTersedia'])
          ..sort((a, b) => val(a['nama'])
              .toLowerCase()
              .compareTo(val(b['nama']).toLowerCase()));
        final kategoriSet = <String>{'ALL'};
        for (final p in allPrograms) {
          kategoriSet.add(_normalizeProgramCategory(p['kategoriProgram']));
        }
        final kategoriList = kategoriSet.toList();
        final activeKategori = kategoriList.contains(daftarUlangKategori)
            ? daftarUlangKategori
            : 'ALL';
        final programs = activeKategori == 'ALL'
            ? allPrograms
            : allPrograms
                .where((p) =>
                    _normalizeProgramCategory(p['kategoriProgram']) ==
                    activeKategori)
                .toList();
        final masa = obj(obj(extra['data'])['masaAktif']);
        final logika = obj(obj(extra['data'])['logikaSistem']);
        final num? sisaRaw =
            masa['sisaBulanBerjalan'] ?? masa['sisaKoutaBulan'];
        final int? sisaBulan = sisaRaw?.round();
        final int sisaKuotaTarget =
            ((masa['sisaKoutaBulan'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30);
        final klaim = logika['klaimTersedia'] == true || sisaKuotaTarget > 0;
        final berakhir = adjustDufahName(val(masa['berakhirPadaDufahNama']));
        final berjalan =
            adjustDufahName(val(obj(masa['dufahSekarangSistem'])['nama']));
        final berakhirTampil =
            berakhir != '—' && berakhir != 'Belum Ditentukan';
        final berjalanTampil =
            berjalan != '—' && berjalan != 'Belum Ditentukan';
        final wajib = logika['butuhDaftarUlang'] == true;
        final periodeBuka =
            val(obj(obj(extra['meta'])['informasiPendaftaranBuka'])['nama']);

        Future<void> openProgramModal(Json p) async {
          final pr = _resolveDaftarUlangPricing(p, sisaKuotaTarget, klaim);
          final isKlaim = pr.mode == 'KLAIM';
          final kat = _normalizeProgramCategory(p['kategoriProgram']);
          var beliAtribut = false;
          var agreed = isKlaim;
          final confirmed = await showModalBottomSheet<({bool confirm, bool attr})>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (sheetCtx) => StatefulBuilder(
              builder: (ctx, setSheetState) {
                final total = isKlaim
                    ? 0
                    : beliAtribut
                        ? pr.nominalDenganAtribut
                        : pr.nominalTanpaAtribut;
                return SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(val(p['nama']),
                                  style:
                                      Theme.of(ctx).textTheme.titleLarge),
                            ),
                            const SizedBox(width: 8),
                            badge(_programCategoryLabel(kat)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (val(p['durasiBulanFormatted']) != '—')
                              val(p['durasiBulanFormatted']),
                            if (val(p['tglProgramFormatted']) != '—')
                              val(p['tglProgramFormatted']),
                            if (periodeBuka != '—') 'Periode $periodeBuka',
                          ].join(' · '),
                          style: const TextStyle(
                              color: MarkazColors.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        if (isKlaim)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: MarkazColors.success
                                  .withValues(alpha: .09),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: MarkazColors.success
                                      .withValues(alpha: .3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Klaim Sisa Kuota (Gratis)',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: MarkazColors.success)),
                                const SizedBox(height: 4),
                                Text(
                                    'Sisa kuota Anda ($sisaKuotaTarget bulan) mencukupi program ini. Pendaftaran langsung aktif tanpa pembayaran.'),
                              ],
                            ),
                          )
                        else ...[
                          if (pr.mode == 'KEKURANGAN')
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: MarkazColors.warning
                                    .withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Kekurangan ${pr.kekuranganBulan} bulan (sisa kuota Anda $sisaKuotaTarget bulan): '
                                '${pr.kekuranganBulan} × ${_rp(pr.tarifPerBulan)}.',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                          const Text('Pilihan atribut',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          RadioListTile<bool>(
                            value: false,
                            groupValue: beliAtribut,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                    color: !beliAtribut
                                        ? MarkazColors.ink
                                        : MarkazColors.line)),
                            title: const Text('Tanpa atribut'),
                            subtitle: Text(
                                'Nominal ${_rp(pr.nominalTanpaAtribut)} (dikurangi Rp 100.000)'),
                            onChanged: (v) =>
                                setSheetState(() => beliAtribut = v ?? false),
                          ),
                          const SizedBox(height: 8),
                          RadioListTile<bool>(
                            value: true,
                            groupValue: beliAtribut,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                    color: beliAtribut
                                        ? MarkazColors.ink
                                        : MarkazColors.line)),
                            title: const Text('Beli atribut'),
                            subtitle: Text(
                                'Nominal ${_rp(pr.nominalDenganAtribut)} (+Rp 100.000)'),
                            onChanged: (v) =>
                                setSheetState(() => beliAtribut = v ?? true),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: MarkazColors.tint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Total tagihan',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w600)),
                                Text(_rp(total),
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            value: agreed,
                            controlAffinity:
                                ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Saya memahami bahwa biaya yang sudah dibayarkan tidak dapat direfund atau dialihkan.',
                              style: TextStyle(fontSize: 13),
                            ),
                            onChanged: (v) =>
                                setSheetState(() => agreed = v ?? false),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(sheetCtx),
                                child: const Text('Batal'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: agreed
                                    ? () => Navigator.pop(sheetCtx, (
                                          confirm: true,
                                          attr: beliAtribut,
                                        ))
                                    : null,
                                child: Text(isKlaim
                                    ? 'Klaim Program'
                                    : 'Buat Tagihan'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
          if (confirmed != null && confirmed.confirm) {
            await send(endpoint, {
              'programId': p['id'],
              'isBeliAtribut': isKlaim ? false : confirmed.attr,
            });
          }
        }

        return [
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Masa aktif',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('${sisaBulan ?? '—'}',
                                  style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              const Flexible(
                                  child: Text('bulan tersisa',
                                      style: TextStyle(
                                          color: MarkazColors.muted))),
                            ]),
                        if (berakhirTampil) ...[
                          const SizedBox(height: 8),
                          Text('Berakhir pada: $berakhir',
                              style:
                                  const TextStyle(color: MarkazColors.muted)),
                        ],
                        if (berjalanTampil) ...[
                          const SizedBox(height: 4),
                          Text('Sedang berjalan: $berjalan',
                              style:
                                  const TextStyle(color: MarkazColors.muted)),
                        ],
                        if (wajib) ...[
                          const SizedBox(height: 12),
                          const Text(
                              'Sistem menandakan Anda wajib mendaftar ulang pada periode ini.',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: MarkazColors.danger)),
                        ],
                      ]))),
          if (klaim)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Daftar Ulang — Tinggal Pilih Program',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(
                              'Anda memiliki sisa kuota $sisaKuotaTarget bulan${berakhirTampil ? ' (berakhir $berakhir)' : ''}. Pilih program untuk periode berikutnya di bawah ini.',
                              style:
                                  const TextStyle(color: MarkazColors.muted)),
                        ]))),
          Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                  klaim ? 'Pilih Program Anda' : 'Memilih Program Pendaftaran',
                  style: Theme.of(context).textTheme.titleLarge)),
          if (kategoriList.length > 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final kat in kategoriList)
                    ChoiceChip(
                      label: Text(_programCategoryLabel(kat)),
                      selected: activeKategori == kat,
                      onSelected: (_) =>
                          updateView(() => daftarUlangKategori = kat),
                    ),
                ],
              ),
            ),
          if (programs.isEmpty)
            const MarkazState(
                title: 'Belum ada program tersedia',
                message:
                    'Pilihan daftar ulang akan tampil saat pendaftaran dibuka.'),
          for (final p in programs)
            Builder(builder: (_) {
              final kat = _normalizeProgramCategory(p['kategoriProgram']);
              final pr =
                  _resolveDaftarUlangPricing(p, sisaKuotaTarget, klaim);
              return panel(
                val(p['nama']),
                [
                  if (pr.mode == 'KLAIM')
                    tile('Rp 0 — Klaim Gratis',
                        fields(p, ['durasiBulanFormatted', 'tglProgramFormatted']))
                  else if (pr.mode == 'KEKURANGAN') ...[
                    tile(
                        '${_rp(pr.nominalTanpaAtribut)} (tanpa atribut)',
                        'Kurang ${pr.kekuranganBulan} bln · sisa kuota $sisaKuotaTarget bln'),
                    tile('Dengan atribut',
                        '${_rp(pr.nominalDenganAtribut)} (+Rp 100.000)'),
                  ] else ...[
                    tile('${_rp(pr.nominalTanpaAtribut)} (tanpa atribut)',
                        fields(p, ['durasiBulanFormatted', 'tglProgramFormatted'])),
                    if (val(p['hargaFormatted']) != '—')
                      tile('Harga normal (dengan atribut)',
                          val(p['hargaFormatted'])),
                  ],
                  primary('Pilih program', () => openProgramModal(p))
                ],
                subtitle: periodeBuka != '—' ? 'Periode $periodeBuka' : null,
                badge: badge(_programCategoryLabel(kat)),
              );
            })
        ];
      case 'Pengumuman':
        final items = rows(data['items']);
        final belum = data['jumlahBelumDibaca'];
        // Ketukan notifikasi: buka satu pengumuman begitu daftar termuat.
        final pendingId = SantriPush.openPengumumanId;
        if (pendingId != null) {
          SantriPush.openPengumumanId = null;
          final target =
              items.where((i) => val(i['id']) == pendingId).firstOrNull;
          if (target != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _openPengumuman(target);
            });
          }
        }
        return [
          if (items.isNotEmpty)
            statistics([
              ('Belum dibaca',
                  belum ??
                      items
                          .where((i) => i['sudahDibaca'] != true)
                          .length),
              ('Total pengumuman', items.length),
            ]),
          if (items.isEmpty)
            const MarkazState(
                title: 'Belum ada pengumuman',
                message:
                    'Pengumuman dari pengurus dan admin akan tampil di sini.'),
          for (final p in items)
            InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openPengumuman(p),
                child: panel(val(p['judul']), [
                  Text(val(p['isi']),
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  tile(val(p['pengirimLabel']), date(p['dibuatAt'])),
                ],
                    // Butir 4: belum dibaca → latar beda (tinted) ala Facebook.
                    badge: p['sudahDibaca'] != true ? badge('Baru') : null,
                    tinted: p['sudahDibaca'] != true)),
        ];
      case 'Pemilihan':
        final s = obj(data['sesi']);
        if (s.isEmpty)
          return [
            const MarkazState(
                title: 'Belum ada sesi pemilihan',
                message:
                    'Sesi dan kandidat akan tampil ketika pemilihan dibuka.')
          ];
        return [
          panel(val(s['judul']), [],
              subtitle: val(s['dufahNama']),
              badge: badge(s['status']),
              tinted: true),
          if (data['sudahMemilih'] == true) tile('Suara Anda sudah tercatat.'),
          for (final p in rows(data['paslon']))
            panel(
                'Paslon ${p['nomorUrut']} · ${val(obj(p['santri1'])['nama'])}',
                [
                  Text(val(obj(p['santri2'])['nama'])),
                  if (p['fotoUrl'] != null)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(val(p['fotoUrl']),
                                height: 160,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const SizedBox(
                                    height: 48,
                                    child: Icon(Icons.people_outline))))),
                  group('Visi dan misi', [Text(val(p['visiMisi']))]),
                  tile('Suara', p['suara']),
                  if (s['status'] == 'BUKA' &&
                      data['bolehMemilih'] == true &&
                      data['sudahMemilih'] != true)
                    primary('Pilih paslon ini', () => vote(s, p))
                ])
        ];
      case 'Galeri':
        return [
          action('Periode: ${val(data['dufahNama'])}', () async {
            final v = await choose('Periode',
                [for (final d in data['dufahList'] ?? []) ('$d', '$d')]);
            if (v != null) {
              period = v;
              await load();
            }
          }),
          if (rows(data['data']).isEmpty)
            const MarkazState(
                title: 'Belum ada album',
                message: 'Coba pilih periode lainnya.'),
          for (final g in rows(data['data']))
            Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                          height: 90,
                          color: MarkazColors.tint,
                          child: const Icon(Icons.photo_library_outlined,
                              size: 36)),
                      Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(val(g['judul']),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 6),
                                Text(
                                    '${val(g['dufahNama'] ?? data['dufahNama'])} • ${date(g['createdAt'])}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                primary('Buka di Google Drive',
                                    () => external(val(g['driveUrl'])),
                                    icon: Icons.open_in_new),
                              ])),
                    ]))
        ];
      case 'Denah Sakan':
        final places = rows(data['data']);
        if (places.isEmpty) return [];
        LatLng point(Json p) => LatLng((p['latitude'] as num).toDouble(),
            (p['longitude'] as num).toDouble());
        return [
          SizedBox(
              height: 320,
              child: FlutterMap(
                  mapController: map,
                  options: MapOptions(
                      initialCenter: point(places.first), initialZoom: 15),
                  children: [
                    TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'site.markazarabiyah.siakad'),
                    MarkerLayer(markers: [
                      for (final p in places)
                        Marker(
                            point: point(p),
                            child: Tooltip(
                                message: val(p['nama']),
                                child: const Icon(Icons.location_on,
                                    color: MarkazColors.ink)))
                    ]),
                    if (route.isNotEmpty)
                      PolylineLayer(polylines: [
                        Polyline(
                            points: route,
                            color: MarkazColors.ink,
                            strokeWidth: 4)
                      ]),
                    const SimpleAttributionWidget(
                        source: Text('OpenStreetMap contributors'))
                  ])),
          section('Lokasi sakan',
              subtitle: 'Ketuk nama untuk menampilkan lokasi di peta.'),
          TextField(
              decoration: const InputDecoration(
                  labelText: 'Cari lokasi', prefixIcon: Icon(Icons.search)),
              onChanged: (value) => updateView(() => searchQuery = value)),
          if (places
              .where((p) => val(p['nama'])
                  .toLowerCase()
                  .contains(searchQuery.toLowerCase()))
              .isEmpty)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Lokasi tidak ditemukan.')),
          for (final p in places.where((p) =>
              val(p['nama']).toLowerCase().contains(searchQuery.toLowerCase())))
            ListTile(
                title: Text(val(p['nama'])),
                subtitle: Text(val(p['deskripsi'])),
                onTap: () => map.move(point(p), 17),
                trailing: IconButton(
                    tooltip: 'Rute ke ${val(p['nama'])}',
                    icon: const Icon(Icons.directions_walk),
                    onPressed: () => run(() async {
                          var perm = await Geolocator.checkPermission();
                          if (perm == LocationPermission.denied)
                            perm = await Geolocator.requestPermission();
                          if (perm == LocationPermission.denied ||
                              perm == LocationPermission.deniedForever)
                            throw const PortalError(
                                'Izinkan lokasi untuk melihat rute.');
                          final pos = await Geolocator.getCurrentPosition();
                          final dst = point(p);
                          final uri = Uri.https(
                              'router.project-osrm.org',
                              '/route/v1/foot/${pos.longitude},${pos.latitude};${dst.longitude},${dst.latitude}',
                              {'overview': 'full', 'geometries': 'geojson'});
                          final response = await http
                              .get(uri)
                              .timeout(const Duration(seconds: 15));
                          final routes =
                              rows(jsonDecode(response.body)['routes']);
                          if (routes.isEmpty)
                            throw const PortalError('Rute belum tersedia.');
                          final points = [
                            for (final pt in routes.first['geometry']
                                ['coordinates'])
                              LatLng((pt[1] as num).toDouble(),
                                  (pt[0] as num).toDouble())
                          ];
                          if (mounted && points.isNotEmpty) {
                            updateRoute(points);
                            map.fitCamera(CameraFit.bounds(
                                bounds: LatLngBounds.fromPoints(points),
                                padding: const EdgeInsets.all(30)));
                          }
                        })))
        ];
      case 'Tasmi’':
        final items = rows(data['items']);
        return [
          statistics([
            ('Total sesi Tasmi’', data['total'] ?? items.length),
            ('Juz terakhir', obj(data['terakhir'])['juz'])
          ]),
          section('Hasil penilaian'),
          if (items.isEmpty)
            const MarkazState(
                title: 'Belum ada hasil Tasmi’',
                message: 'Hasil tampil setelah penilai mencatat sesi Anda.'),
          for (final t in items)
            panel(
                'Juz ${val(t['juz'])}',
                [
                  Text(fields(t, [
                    'surahNama',
                    'ayatDari',
                    'surahSampaiNama',
                    'ayatSampai'
                  ])),
                  const SizedBox(height: 12),
                  statistics([
                    ('Tahfidz', t['nilaiTahfidz']),
                    ('Tahsin', t['nilaiTahsin']),
                    ('Tartil', t['nilaiTartil']),
                    ('Adab', t['nilaiAdab'])
                  ]),
                  tile('Rata-rata', null, t['rataRata']),
                  if (t['catatan'] != null)
                    Text('Catatan penguji: ${t['catatan']}'),
                ],
                subtitle: date(t['tanggal']))
        ];
      case 'Nadi Hufadz':
        return [
          panel(
              data['sudahDaftar'] == true
                  ? 'Sudah terdaftar'
                  : data['pendaftaranDibuka'] == true
                      ? 'Pendaftaran dibuka'
                      : 'Pendaftaran ditutup',
              [Text(val(data['dufahAktif']))],
              tinted: true),
          if (data['sudahDaftar'] != true && data['pendaftaranDibuka'] == true)
            primary('Daftar Nadi Hufadz', () async {
              if (await confirm('Daftar Nadi Hufadz?', val(data['dufahAktif'])))
                await send(endpoint, {});
            }),
          for (final r in rows(data['riwayat']))
            panel(val(r['dufahNama']), [
              tile('Kehadiran', r['kehadiran']),
              section('Catatan setoran harian',
                  subtitle: '${rows(r['setoran']).length} setoran tercatat'),
              if (rows(r['setoran']).isEmpty)
                const Text('Belum ada setoran pada periode ini.'),
              for (final t in rows(r['setoran']))
                tile(fields(t, ['surat', 'ayat']),
                    [date(t['tanggal']), fields(t, ['penyimak', 'catatan'])]
                        .where((v) => v.isNotEmpty).join(' · ')),
              if (r['tasmi'] != null)
                action('Lihat syahadah', () => document('nadi', r['id'])),
              if (r['tasmi'] != null)
                tile('Hasil Tasmi’',
                    fields(obj(r['tasmi']), ['juzTeks', 'predikat', 'penguji']))
            ])
        ];
      case 'Berita Acara':
        final records = rows(obj(data['data'])['absenList']);
        final pending =
            records.where((a) => obj(a['beritaAcara']).isEmpty).length;
        final visible = records
            .where((a) =>
                recordFilter == 'Semua' ||
                (recordFilter == 'Belum diisi'
                    ? obj(a['beritaAcara']).isEmpty
                    : obj(a['beritaAcara']).isNotEmpty))
            .toList();
        return [
          statistics([
            ('Belum diisi', pending),
            ('Sudah diisi', records.length - pending)
          ]),
          filters(['Semua', 'Belum diisi', 'Sudah diisi']),
          if (visible.isEmpty)
            const MarkazState(
                title: 'Tidak ada catatan pada pilihan ini',
                message: 'Pilih status lain untuk melihat berita acara.'),
          for (final a in visible)
            panel(
                val(obj(a['user'])['nama']),
                [
                  Text('Materi: ${val(a['materi'])}'),
                  if (obj(a['beritaAcara']).isNotEmpty) ...[
                    const SizedBox(height: 8),
                    badge(obj(a['beritaAcara'])['konfirmasiHadir'] == true
                        ? 'Hadir'
                        : 'Tidak hadir'),
                    tile('Catatan', obj(a['beritaAcara'])['catatan']),
                  ],
                  FilledButton.icon(
                      onPressed: working ? null : () => beritaForm(a),
                      icon: const Icon(Icons.edit_note),
                      label: Text(obj(a['beritaAcara']).isEmpty
                          ? 'Isi berita acara'
                          : 'Ubah berita acara')),
                ],
                subtitle: '${date(a['tanggal'])} • ${readable(a['sesi'])}')
        ];
      case 'Lapor Mukholif':
        return [
          primary('Buat laporan', () async {
            await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ServiceRequestForm(
                          permit: false,
                          ownerId: val(user['id']),
                          canChooseReporter: data['isLajnah'] == true,
                          searchPeople: (query) async => rows(await get(
                                  'mukholif/search-santri?q=${Uri.encodeQueryComponent(query)}'))
                              .where((s) => s['id'] != user['id'])
                              .toList(),
                          onSubmit: (body) => send(endpoint, body),
                        )));
          }),
          if (rows(data['laporanList']).isEmpty)
            const MarkazState(
                title: 'Belum ada laporan',
                message: 'Laporan yang sudah dikirim akan tampil di sini.'),
          section('Laporan terkirim',
              subtitle: '${rows(data['laporanList']).length} laporan'),
          for (final r in rows(data['laporanList']))
            panel(
                val(r['tempatMelanggar']),
                [
                  Text(fields(r, ['perkataanYgDiucapkan', 'detailKejadian'])),
                  if (r['status'] != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: badge(r['status'])),
                ],
                subtitle: date(r['waktuMelanggar']))
        ];
      case 'Eksekusi Iqob':
        return [
          section('Tugas yang perlu diselesaikan',
              subtitle: '${rows(data).length} santri'),
          if (rows(data).isEmpty)
            const MarkazState(
                title: 'Tidak ada tugas iqob',
                message:
                    'Tugas yang memerlukan tindak lanjut akan tampil di sini.'),
          for (final p in rows(data))
            panel(val(p['santriNama']), [
              Text(fields(p, ['santriAsrama', 'santriKelas']),
                  style: Theme.of(context).textTheme.bodySmall),
              tile(
                  'Tanggal laporan', date(obj(p['laporan'])['waktuMelanggar'])),
              for (final k in ['Sounding', 'Jawal', 'Penyetoran'])
                if (p['iqob$k'] == true && p['iqob${k}Done'] == true)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.check_circle_outline,
                          color: MarkazColors.success),
                      title: Text('$k selesai')),
              for (final k in ['Sounding', 'Jawal', 'Penyetoran'])
                if (p['iqob$k'] == true && p['iqob${k}Done'] != true)
                  action('Selesaikan $k', () async {
                    if (await confirm('Konfirmasi $k', val(p['santriNama'])))
                      await send(endpoint, {
                        'pelanggarId': p['id'],
                        'iqobType': k.toUpperCase()
                      });
                  })
            ])
        ];
      case 'Tadrib Funun':
        final dufahAktif = val(data['dufahAktif']);
        final buka = data['pendaftaranDibuka'] == true;
        final sudah = data['sudahDaftar'] == true;
        final terdaftarIds = (data['jenisTerdaftarIds'] as List? ?? [])
            .map((e) => e.toString())
            .toSet();
        final jenisList = rows(data['jenisList']);
        final jenisBisaDiikuti = jenisList
            .where((j) => !terdaftarIds.contains(val(j['id'])))
            .toList();
        final selectedJenis = jenisBisaDiikuti.any(
                (j) => val(j['id']) == tadribJenisId)
            ? tadribJenisId
            : null;
        final riwayatTadrib = rows(data['riwayat']);
        return [
          if (sudah)
            panel(
              'Terdaftar di ${terdaftarIds.length} jenis',
              [
                Text(
                  jenisBisaDiikuti.isNotEmpty
                      ? 'Pada $dufahAktif — Anda masih bisa menambah jenis lain di bawah ini.'
                      : 'Pada $dufahAktif.',
                ),
              ],
              tinted: true,
            ),
          if (dufahAktif != '—')
            if (buka && jenisBisaDiikuti.isNotEmpty)
              panel(
                'Pendaftaran Tadrib Funun $dufahAktif dibuka',
                [
                  const Text(
                      'Pilih jenis ekstrakurikuler yang ingin Anda ikuti:'),
                  const SizedBox(height: 10),
                  for (final j in jenisBisaDiikuti)
                    RadioListTile<String>(
                      value: val(j['id']),
                      groupValue: selectedJenis,
                      contentPadding: EdgeInsets.zero,
                      title: Text(val(j['nama'])),
                      subtitle: Text(
                        'Min. hadir ${val(j['minHadir'])}x${j['deskripsi'] != null && val(j['deskripsi']) != '—' ? ' · ${val(j['deskripsi'])}' : ''}',
                      ),
                      onChanged: (v) => updateView(() => tadribJenisId = v),
                    ),
                  primary('Daftar Tadrib Funun', () async {
                    if (selectedJenis == null) {
                      throw const PortalError(
                          'Pilih jenis ekstrakurikuler terlebih dahulu.');
                    }
                    final picked = jenisBisaDiikuti
                        .firstWhere((j) => val(j['id']) == selectedJenis);
                    if (await confirm(
                        'Daftar Tadrib Funun?', val(picked['nama']))) {
                      await send(endpoint, {'jenisId': selectedJenis});
                      tadribJenisId = null;
                    }
                  }),
                ],
              )
            else if (buka && jenisList.isNotEmpty && jenisBisaDiikuti.isEmpty)
              panel(
                'Sudah terdaftar semua jenis',
                [
                  Text(
                      'Anda sudah terdaftar di seluruh jenis Tadrib Funun pada $dufahAktif.')
                ],
              )
            else if (!buka && terdaftarIds.isEmpty)
              panel(
                'Pendaftaran ditutup',
                [
                  Text(
                      'Pendaftaran Tadrib Funun $dufahAktif sudah ditutup. Silakan tunggu periode berikutnya.')
                ],
              ),
          if (riwayatTadrib.isEmpty)
            const MarkazState(
              title: 'Belum ada riwayat Tadrib Funun',
              message:
                  'Riwayat keikutsertaan dan kehadiran akan tampil di sini.',
            ),
          for (final r in riwayatTadrib)
            Builder(builder: (_) {
              final jenis = obj(r['jenis']);
              final hadir = (r['kehadiran'] as num?)?.toInt() ?? 0;
              final minHadir =
                  ((r['minHadir'] as num?)?.toInt() ?? 1).clamp(1, 100);
              final diterbitkan = r['diterbitkan'] == true;
              final eligible = r['eligible'] == true;
              return panel(
                val(jenis['nama']),
                [
                  Text(
                    'Kehadiran: $hadir/$minHadir · Daftar ${date(r['tanggalDaftar'])}',
                    style: const TextStyle(color: MarkazColors.muted),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                      value: (hadir / minHadir).clamp(0.0, 1.0)),
                  const SizedBox(height: 10),
                  if (rows(r['hadir']).isEmpty)
                    const Text('Belum ada catatan kehadiran.')
                  else
                    for (final h in rows(r['hadir']))
                      tile(
                        'Pertemuan ${val(h['pertemuanKe'])}',
                        '${date(h['tanggal'])} · Dicatat: ${val(h['pencatat'])}',
                      ),
                  if (diterbitkan) ...[
                    tile(
                      'Syahadah terbit',
                      '${date(r['diterbitkanAt'])}${r['diterbitkanOleh'] != null ? ' · oleh ${val(r['diterbitkanOleh'])}' : ''}',
                    ),
                    action(
                      'Lihat & unduh syahadah',
                      () => document('tadrib-funun', r['id']),
                      icon: Icons.workspace_premium_outlined,
                    ),
                  ],
                ],
                subtitle: val(r['dufahNama']),
                badge: diterbitkan
                    ? badge('Syahadah Terbit')
                    : eligible
                        ? badge('Layak Syahadah')
                        : null,
              );
            }),
        ];
      case 'Tauzi’ Fushul':
        final tauziPrograms = rows(data['programs'])
          ..sort((a, b) => val(a['nama_indo'])
              .toLowerCase()
              .compareTo(val(b['nama_indo']).toLowerCase()));
        Future<void> showTauziHasil() async {
          await get('/api/tauzi/auth/login', body: {'nis': user['id']});
          final d = await get('/api/tauzi/hasil');
          final breakdown = rows(d['breakdown']);
          final benarCount =
              breakdown.where((q) => q['isCorrect'] == true).length;
          if (!mounted) return;
          updateView(() => working = false);
          await detailSheet('Hasil tes penempatan', [
            statistics([
              ('Nilai tahriri', d['nilaiTahriri']),
              ('Benar', '$benarCount / ${breakdown.length}'),
            ]),
            section('Rincian & kunci jawaban'),
            for (var i = 0; i < breakdown.length; i++)
              Builder(builder: (_) {
                final q = breakdown[i];
                final opts = rows(q['jawabanList']);
                final userAns = q['userAnswerId'];
                final isRight = q['isCorrect'] == true;
                final qiraah = obj(q['qiraah']);
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Soal ${i + 1}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            badge(isRight ? 'Benar' : 'Salah'),
                          ],
                        ),
                        if (qiraah.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: MarkazColors.tint,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: MarkazColors.gold),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  val(qiraah['judul']).trim().isNotEmpty &&
                                          val(qiraah['judul']) != '—'
                                      ? val(qiraah['judul'])
                                      : 'Teks Qiraah',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: MarkazColors.warning,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Html(data: val(qiraah['teks'])),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Html(data: val(q['pertanyaan'])),
                        if (userAns == null)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 6),
                            child: Text('Tidak dijawab',
                                style: TextStyle(
                                    color: MarkazColors.danger,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                          ),
                        for (final o in opts)
                          Builder(builder: (_) {
                            final isUser = o['id'] == userAns;
                            final isKey = o['isCorrect'] == true;
                            final Color bg = isKey
                                ? MarkazColors.success.withValues(alpha: .12)
                                : isUser
                                    ? MarkazColors.danger
                                        .withValues(alpha: .10)
                                    : MarkazColors.ivory;
                            final Color bd = isKey
                                ? MarkazColors.success
                                : isUser
                                    ? MarkazColors.danger
                                    : MarkazColors.line;
                            return Container(
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: bd),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Html(data: val(o['teks'])),
                                  if (isKey || isUser)
                                    Text(
                                      isKey && isUser
                                          ? 'Jawaban Anda · Benar'
                                          : isKey
                                              ? 'Kunci jawaban'
                                              : 'Jawaban Anda',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isKey
                                            ? MarkazColors.success
                                            : MarkazColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                );
              }),
          ]);
        }

        return [
          panel('1. Program tujuan',
              [Text(val(obj(obj(data['riwayat'])['program'])['nama_indo']))],
              tinted: true),
          action('Pilih program tujuan', () async {
            final v = await choose('Program', [
              for (final p in tauziPrograms)
                (val(p['id']), val(p['nama_indo']))
            ]);
            if (v != null) await send(endpoint, {'programId': v});
          }),
          section('2. Tes penempatan'),
          primary('Kerjakan tes penempatan', () async {
            await get('/api/tauzi/auth/login', body: {'nis': user['id']});
            try {
              final d = await get('/api/tauzi/soal');
              await exam(obj(d), true);
            } on PortalError catch (e) {
              if (e.code != 403) rethrow;
              await showTauziHasil();
            }
          }),
          section('3. Hasil penempatan'),
          action('Hasil tes penempatan', showTauziHasil)
        ];
      default:
        return [];
    }
  }
}
