import '../widgets/markaz_components.dart';
import '../theme/markaz_theme.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';
import 'api.dart';
import 'exam/answer_journal.dart';
import 'exam/keyboard.dart';
import 'exam/guard.dart';
part 'exam/question_controls.dart';

class ExamPage extends StatefulWidget {
  const ExamPage(
      {super.key,
      required this.api,
      required this.data,
      required this.owner,
      required this.tauzi});
  final SantriApi api;
  final Json data;
  final bool tauzi;
  final String owner;
  @override
  State<ExamPage> createState() => _Exam();
}

class _Exam extends State<ExamPage> with WidgetsBindingObserver {
  final keyboard = ExamKeyboardController();
  late final journal = AnswerJournal(
      key: AnswerJournal.storageKey(
          widget.api.origin.toString(), widget.owner, session),
      read: (k) => widget.api.vault.read(key: k),
      write: (k, v) => widget.api.vault.write(key: k, value: v));
  List<Json> get qs => rows(
      (ready ? journal.exam : widget.data)[widget.tauzi ? 'soalList' : 'soal']);
  String id(Json q) => val(q[widget.tauzi ? 'id' : 'soalId']);
  String get session => val(widget.data[widget.tauzi ? 'attemptId' : 'sesiId']);
  Json get answers => journal.answers;
  int index = 0, remaining = 0, failures = 0, violations = 0, _pulseCount = 0;
  static const int maxViolations = 2;
  bool ready = false,
      sending = false,
      locked = false,
      monitoredOnly = false,
      initializing = true,
      checking = false,
      leaving = false,
      _violationCountedForPause = false,
      _loadingTauziHasil = false;
  Json? _tauziHasil;
  String? _tauziHasilError;
  int _tauziHasilPage = 1;
  static const int _tauziHasilPerPage = 10;

  static const List<double> _fontSteps = [0.85, 1.0, 1.15, 1.30];
  int _fontStepIndex = 1;
  double get examFontScale => _fontSteps[_fontStepIndex];
  double _tableZoom = 1.0;
  String? _activeStabiloCategory;
  int? _activeRelasiLeft;
  int? _activeMatchLeft;
  int localWrites = 0;
  bool get localSaving => localWrites > 0;
  bool get editable =>
      ready && !journal.sealed && journal.persistenceError == null && locked;
  bool get _useMobileSync => widget.data['mobileSync'] != false;
  final Map<String, String> _syncedAnswers = {};
  Future<void>? _inFlightFlush;
  String? problem, warningBanner;
  DateTime? deadline, hidden, retryAt;
  Timer? tick, debounce, absence;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    init();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void updateUi(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Future<dynamic> _callTauziWithReauth(String path,
      {String method = 'GET', Json? body}) async {
    try {
      return await widget.api.call(path, method: method, body: body);
    } on PortalError catch (e) {
      if (e.code != 401) rethrow;
      await widget.api.call('/api/tauzi/auth/login',
          method: 'POST', body: {'nis': widget.owner});
      return widget.api.call(path, method: method, body: body);
    }
  }

  Future<void> _fetchTauziHasil() async {
    if (!widget.tauzi || _loadingTauziHasil) return;
    updateUi(() {
      _loadingTauziHasil = true;
      _tauziHasilError = null;
    });
    try {
      final res = obj(await _callTauziWithReauth('/api/tauzi/hasil'));
      if (mounted) {
        setState(() {
          _tauziHasil = res;
          _tauziHasilPage = 1;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _tauziHasilError = message(e));
      }
    } finally {
      if (mounted) {
        setState(() => _loadingTauziHasil = false);
      }
    }
  }

  Future<void> init() async {
    try {
      await ExamGuard.setKeepScreenOn(true);
      final initial = <String, dynamic>{
        for (final q in qs)
          id(q): widget.tauzi
              ? obj(obj(widget.data['savedResponses'])[id(q)])
              : {
                  'opsiId': q['opsiTerpilih'],
                  'rpiId': q['rpiId'],
                  'jawabanTeks': q['jawabanTeks'],
                  'jawabanData': q['jawabanData'] is String
                      ? jsonDecode(q['jawabanData'])
                      : q['jawabanData']
                }
      };
      for (final entry in initial.entries) {
        _syncedAnswers[entry.key] = jsonEncode(entry.value);
      }
      final data = {
        ...widget.data,
        'localDeadline': widget.data['localDeadline'] ??
            DateTime.now()
                .add(Duration(
                    seconds:
                        (widget.data['sisaWaktuDetik'] as num?)?.toInt() ?? 0))
                .toIso8601String(),
        'tauzi': widget.tauzi
      };
      await journal.restore(initial, data);
      if (!widget.tauzi &&
          widget.data['serverAuthorized'] == true &&
          journal.restoredFromDisk) {
        final freshRemaining =
            (widget.data['sisaWaktuDetik'] as num?)?.toInt() ?? 0;
        if (freshRemaining > 0) {
          await journal.resumeAuthorized(
              freshExam: data, serverAnswers: initial);
        }
      }
      // Migrate old unsent drafts without deleting the original copy.
      if (journal.revision == 0 && !journal.sealed) {
        final legacy = await widget.api.vault
            .read(key: 'siakad.exam.${widget.owner}.$session');
        if (legacy != null) {
          for (final entry in obj(jsonDecode(legacy)).entries) {
            await journal.edit(entry.key, obj(entry.value));
          }
        }
      }
      deadline = DateTime.parse(journal.exam['localDeadline']);
      if (!widget.tauzi && !journal.sealed && journal.exam['running'] == true) {
        await journal.seal('LOCK_LOST');
      }
      if (!widget.tauzi &&
          !journal.sealed &&
          DateTime.now().isAfter(deadline!)) {
        await journal.seal('TIME_UP');
      }
      if (!journal.sealed) {
        final mode = await ExamGuard.begin();
        locked = true;
        monitoredOnly = mode == ExamGuardMode.monitored;
        if (!widget.tauzi) {
          journal.exam['running'] = true;
          await journal.persist();
        }
      } else {
        try {
          locked = await ExamGuard.active();
          await release();
        } on MissingPluginException {
          locked = false;
        }
      }
      if (!mounted) {
        if (locked) await ExamGuard.end();
        await ExamGuard.setKeepScreenOn(false);
        return;
      }
      ready = true;
      initializing = false;
      refresh();
      ExamGuard.channel.setMethodCallHandler((call) async {
        if (call.method == 'interrupted') {
          await finish('LOCK_LOST');
        } else if (call.method == 'violation') {
          final args = obj(call.arguments);
          final msg = args['message'] is String &&
                  (args['message'] as String).trim().isNotEmpty
              ? args['message'] as String
              : 'Aktivitas keluar layar ujian terdeteksi.';
          await _recordViolation(msg);
        }
      });
      tick = Timer.periodic(const Duration(seconds: 1), (_) => pulse());
      pulse();
      await flush();
      if (widget.tauzi && journal.sealed && journal.confirmed) {
        unawaited(_fetchTauziHasil());
      }
    } catch (e) {
      problem = message(e);
      initializing = false;
      refresh();
    }
  }

  String message(Object e) => e is PlatformException
      ? (e.message ?? 'Mode ujian tidak tersedia.')
      : e.toString();

  void pulse() {
    if (!mounted || !ready) return;
    _pulseCount++;
    if (!journal.sealed) {
      if (!widget.tauzi) {
        remaining =
            deadline!.difference(DateTime.now()).inSeconds.clamp(0, 1 << 30);
        if (remaining == 0) {
          finish('TIME_UP');
          return;
        }
        if (remaining % 15 == 0) syncTime();
      } else if (_pulseCount % 15 == 0) {
        _checkTauziGuard();
      }
    }
    if (journal.pending &&
        !sending &&
        (retryAt == null || DateTime.now().isAfter(retryAt!))) {
      flush();
    }
    refresh();
  }

  Future<void> _checkTauziGuard() async {
    if (checking || journal.sealed) return;
    checking = true;
    try {
      if (!await ExamGuard.active()) {
        await finish('LOCK_LOST');
      }
    } catch (_) {
      // Abaikan error sementara pada pemeriksaan lock.
    } finally {
      checking = false;
    }
  }

  Future<void> syncTime() async {
    if (checking || journal.sealed || widget.tauzi) return;
    checking = true;
    try {
      if (!await ExamGuard.active()) {
        await finish('LOCK_LOST');
        return;
      }
      final d = await widget.api.call(
          '/api/santri/ujian/status?sesiId=${Uri.encodeComponent(session)}&unsaved=${journal.pending ? 1 : 0}');
      if (d['status'] != 'MENGERJAKAN') {
        await finish('SERVER_CLOSED');
        return;
      }
      if (d['sisaWaktuDetik'] is num) {
        deadline = DateTime.now()
            .add(Duration(seconds: (d['sisaWaktuDetik'] as num).toInt()));
        journal.exam['localDeadline'] = deadline!.toIso8601String();
        await journal.persist();
      }
      if (!await ExamGuard.active()) await finish('LOCK_LOST');
    } catch (e) {
      problem = message(e);
    } finally {
      checking = false;
      refresh();
    }
  }

  Future<void> _recordViolation(String detail, {bool fromPause = false}) async {
    if (!ready || journal.sealed) return;
    if (fromPause && _violationCountedForPause) return;
    if (!fromPause) _violationCountedForPause = true;
    violations++;
    if (violations > maxViolations) {
      await finish('LOCK_LOST');
      return;
    }
    warningBanner =
        'Peringatan pengawasan ($violations/$maxViolations): $detail Pelanggaran berikutnya otomatis mengumpulkan ujian.';
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!ready || journal.sealed) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      hidden ??= DateTime.now();
      absence ??= Timer(const Duration(seconds: 5), () => finish('TAB_CLOSE'));
    }
    if (state == AppLifecycleState.resumed) {
      absence?.cancel();
      absence = null;
      if (hidden != null &&
          DateTime.now().difference(hidden!) >= const Duration(seconds: 5)) {
        finish('TAB_CLOSE');
      } else {
        if (hidden != null) {
          _recordViolation(
            'Terdeteksi keluar sementara dari layar ujian.',
            fromPause: true,
          );
        }
        if (widget.tauzi) {
          _checkTauziGuard();
        } else {
          syncTime();
        }
      }
      hidden = null;
      _violationCountedForPause = false;
    }
  }

  Future<void> edit(Json q, Json diff) async {
    if (!editable) return;
    localWrites++;
    problem = null;
    refresh();
    try {
      await journal.edit(id(q), diff);
    } catch (e) {
      problem = journal.persistenceError ?? message(e);
    } finally {
      localWrites--;
      refresh();
    }
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 550), flush);
  }

  Future<void> retryLocal() async {
    try {
      await journal.persist();
      problem = null;
      if (journal.sealed) await release();
      await flush(force: true);
    } catch (e) {
      problem = message(e);
    }
    refresh();
  }

  Future<void> flush({bool force = false}) async {
    if (_inFlightFlush != null) {
      if (!force) return;
      try {
        await _inFlightFlush;
      } catch (_) {}
    }
    if (!ready || journal.persistenceError != null || !journal.pending) return;
    final run = _performFlush();
    _inFlightFlush = run;
    try {
      await run;
    } finally {
      if (identical(_inFlightFlush, run)) {
        _inFlightFlush = null;
      }
    }
  }

  Future<void> _performFlush() async {
    if (sending || !ready || journal.persistenceError != null || !journal.pending) {
      return;
    }
    sending = true;
    refresh();
    try {
      await journal.settled;
      final snapshot = journal.snapshot();
      await journal.settled;
      final rev = snapshot['revision'] as int;
      if (widget.tauzi) {
        if (!journal.sealed) {
          try {
            await _callTauziWithReauth('/api/tauzi/autosave',
                method: 'POST', body: {'jawaban': snapshot['answers']});
          } on PortalError catch (e) {
            if (e.code != 403) rethrow;
          }
        } else {
          try {
            await _callTauziWithReauth('/api/tauzi/submit',
                method: 'POST', body: {'jawaban': snapshot['answers']});
          } on PortalError catch (e) {
            // Bila server sudah menandai sudahUjian == true (403), tetap anggap tersubmit & ambil hasil.
            if (e.code != 403) rethrow;
          }
        }
        await journal.acknowledge(rev, finalized: journal.sealed);
        if (journal.sealed && journal.confirmed) {
          unawaited(_fetchTauziHasil());
        }
      } else if (_useMobileSync) {
        try {
          final response = await widget.api.call('/api/santri/ujian/mobile-sync',
              method: 'POST',
              body: {'sesiId': session, ...snapshot, 'violations': violations});
          if (response['success'] != true || response['revision'] != rev) {
            throw const PortalError(
                'Server belum mengonfirmasi revisi jawaban ini. Draf tetap disimpan.');
          }
          await journal.acknowledge(rev,
              finalized: response['finalized'] == true,
              review: response['needsReview'] == true);
          if (response['expired'] == true && !journal.sealed) {
            await finish('TIME_UP');
          }
        } on PortalError catch (e) {
          if (e.code != 404) rethrow;
          await _flushLegacyExam(snapshot, rev);
        }
      } else {
        await _flushLegacyExam(snapshot, rev);
      }
      failures = 0;
      retryAt = DateTime.now().add(const Duration(seconds: 2));
      problem = null;
    } catch (e) {
      failures = (failures + 1).clamp(1, 5);
      retryAt = DateTime.now().add(Duration(seconds: 1 << failures));
      problem = message(e);
    } finally {
      sending = false;
      refresh();
    }
  }

  Future<void> _flushLegacyExam(Json snapshot, int rev) async {
    final answersMap = obj(snapshot['answers']);
    final pendingAck = <String, String>{};
    for (final entry in answersMap.entries) {
      final valMap = obj(entry.value);
      final encoded = jsonEncode(valMap);
      if (_syncedAnswers[entry.key] == encoded) continue;
      try {
        await widget.api.call('/api/santri/ujian/jawab',
            method: 'POST',
            body: {'sesiId': session, 'soalId': entry.key, ...valMap});
        pendingAck[entry.key] = encoded;
      } on PortalError catch (e) {
        // Saat ujian sudah ditutup/waktu habis namun santri melakukan submit final,
        // jangan blokir pemanggilan /api/santri/ujian/submit.
        final msg = e.message.toLowerCase();
        if (journal.sealed &&
            e.code == 400 &&
            (msg.contains('waktu') ||
                msg.contains('habis') ||
                msg.contains('ditutup'))) {
          break;
        }
        rethrow;
      }
    }
    _syncedAnswers.addAll(pendingAck);
    if (journal.sealed && journal.reason != 'SERVER_CLOSED') {
      try {
        await widget.api.call('/api/santri/ujian/submit',
            method: 'POST',
            body: {'sesiId': session, 'reason': journal.reason ?? 'MANUAL'});
      } on PortalError catch (e) {
        final msg = e.message.toLowerCase();
        if (!(e.code == 400 &&
            (msg.contains('sudah ditutup') ||
                msg.contains('disubmit sebelumnya')))) {
          rethrow;
        }
      }
    }
    await journal.acknowledge(rev, finalized: journal.sealed);
  }

  Future<void> release() async {
    if (!locked) return;
    await ExamGuard.end();
    locked = false;
  }

  Future<void> finish(String reason) async {
    if (!ready) return;
    keyboard.close();
    absence?.cancel();
    absence = null;
    try {
      await journal.seal(reason);
      await release();
      await flush(force: true);
    } catch (e) {
      problem = journal.persistenceError ?? message(e);
    }
    refresh();
  }

  Future<void> confirm() async {
    keyboard.close();
    final doubtfulIndices = <int>[
      for (var i = 0; i < qs.length; i++)
        if (_isDoubtful(qs[i])) i,
    ];
    final unansweredIndices = <int>[
      for (var i = 0; i < qs.length; i++)
        if (!_isAnswered(qs[i])) i,
    ];
    final answeredCleanCount = qs
        .where((q) => _isAnswered(q) && !_isDoubtful(q))
        .length;
    final canSubmit =
        !localSaving && doubtfulIndices.isEmpty && unansweredIndices.isEmpty;

    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const MarkazDialogTitle('Ringkasan Ujian',
            icon: Icons.task_alt_outlined),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _summaryChip('Terjawab', '$answeredCleanCount/${qs.length}',
                    MarkazColors.success),
                _summaryChip('Ragu-Ragu', '${doubtfulIndices.length}',
                    MarkazColors.warning),
                _summaryChip('Belum Dijawab', '${unansweredIndices.length}',
                    MarkazColors.danger),
              ],
            ),
            if (doubtfulIndices.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MarkazColors.warning.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: MarkazColors.warning.withValues(alpha: .4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Soal Ragu-Ragu (${doubtfulIndices.length})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: MarkazColors.warning,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final i in doubtfulIndices)
                          ActionChip(
                            label: Text('${i + 1}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white)),
                            backgroundColor: MarkazColors.warning,
                            side: BorderSide.none,
                            onPressed: () {
                              Navigator.pop(c, false);
                              _goToQuestion(i);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (unansweredIndices.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MarkazColors.danger.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: MarkazColors.danger.withValues(alpha: .4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Soal Belum Dijawab (${unansweredIndices.length})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: MarkazColors.danger,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final i in unansweredIndices)
                          ActionChip(
                            label: Text('${i + 1}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white)),
                            backgroundColor: MarkazColors.danger,
                            side: BorderSide.none,
                            onPressed: () {
                              Navigator.pop(c, false);
                              _goToQuestion(i);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (!canSubmit) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MarkazColors.danger.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: MarkazColors.danger.withValues(alpha: .45)),
                ),
                child: const Text(
                  'Anda belum bisa mengumpulkan jawaban. Pastikan semua soal sudah dijawab dan tidak ada yang ditandai ragu-ragu. Ketuk nomor soal di atas untuk melengkapinya.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: MarkazColors.danger,
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 14),
              const Text(
                'Jawaban akan dikunci setelah dikirim. Jika jaringan terputus, jawaban tetap tersimpan di perangkat dan dikirim otomatis saat tersambung.',
                style: TextStyle(fontSize: 13, color: MarkazColors.muted),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kembali ke Soal')),
          FilledButton(
              onPressed: canSubmit ? () => Navigator.pop(c, true) : null,
              child: const Text('Kumpulkan Jawaban')),
        ],
      ),
    );
    if (yes == true) await finish('MANUAL');
  }

  Widget _summaryChip(String label, String count, Color accent) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withValues(alpha: .35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 11, color: MarkazColors.muted)),
            Text(count,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold, color: accent)),
          ],
        ),
      );

  Future<void> leave() async {
    try {
      if (ready) await journal.persist();
      await release();
      await ExamGuard.setKeepScreenOn(false);
      if (mounted) {
        setState(() => leaving = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    } catch (e) {
      problem = message(e);
      refresh();
    }
  }

  @override
  void dispose() {
    tick?.cancel();
    debounce?.cancel();
    absence?.cancel();
    keyboard.dispose();
    ExamGuard.channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    if (locked) ExamGuard.end().catchError((_) {});
    ExamGuard.setKeepScreenOn(false);
    super.dispose();
  }

  String get saveLabel => journal.persistenceError != null
      ? 'Belum tersimpan'
      : localSaving
          ? 'Menyimpan…'
          : sending
              ? 'Mengirim…'
              : journal.pending
                  ? 'Tersimpan lokal'
                  : 'Tersimpan di server';

  void _goToQuestion(int target) {
    if (qs.isEmpty) return;
    keyboard.close();
    setState(() {
      index = target.clamp(0, qs.length - 1);
      _activeStabiloCategory = null;
      _activeRelasiLeft = null;
      _activeMatchLeft = null;
    });
  }

  String _readableType(dynamic raw) {
    final code = raw?.toString().trim().toUpperCase() ?? '';
    return switch (code) {
      'PG' => 'Pilihan Ganda',
      'PG_MULTI' => 'Pilihan Ganda Kompleks',
      'BENAR_SALAH' => 'Benar / Salah',
      'MUFRODAT' => 'Mufrodat',
      'ISIAN_SAMPING' => 'Isian Samping',
      'ISIAN_BAWAH' => 'Isian Bawah',
      'MENJODOHKAN' => 'Menjodohkan',
      'DRAG_KATEGORI' => 'Klasifikasi Kategori',
      'SUSUN_HURUF' => 'Susun Huruf',
      'MENGURUTKAN' => 'Mengurutkan',
      'DRAG_TO_BLANK' => 'Lengkapi Paragraf',
      'PARAGRAF_RUMPANG' => 'Paragraf Rumpang',
      'TABEL_TASRIF' => 'Tabel Tasrif',
      'IDENTIFIKASI_KESALAHAN' => 'Identifikasi Kesalahan',
      'STABILO_SYNTAX' => 'Stabilo Sintaksis',
      'JARING_RELASI' => 'Jaring Relasi',
      'ESSAY' => 'Esai',
      'ESSAY_SINGKAT' => 'Esai Singkat',
      'ESSAY_PANJANG' => 'Esai Panjang',
      'ESSAY_ARAB' => 'Esai Arab',
      'ESSAY_GAMBAR' => 'Esai Gambar',
      'KITABAH' => 'Kitabah',
      '' => 'Soal',
      _ => code.replaceAll('_', ' '),
    };
  }

  (int, int) _sectionPosition(Json q) {
    final mapelKey = val(q['mapelId'] ?? q['namaMapel']);
    final tipeKey = val(q['tipeSoal']);
    final same = <Json>[
      for (final item in qs)
        if (val(item['mapelId'] ?? item['namaMapel']) == mapelKey &&
            val(item['tipeSoal']) == tipeKey)
          item,
    ];
    final pos = same.indexWhere((item) => id(item) == id(q));
    return (
      pos >= 0 ? pos + 1 : index + 1,
      same.isNotEmpty ? same.length : qs.length
    );
  }

  bool _isDoubtful(Json q) => widget.tauzi
      ? obj(answers[id(q)])['ragu'] == true
      : obj(answers[id(q)])['rpiId'] != null;

  bool _isAnswered(Json q) {
    final a = obj(answers[id(q)]);
    if (widget.tauzi) return a['jawabanId'] != null;
    if (a['opsiId'] != null) return true;
    final t = a['jawabanTeks']?.toString().trim() ?? '';
    if (t.isNotEmpty) return true;
    final d = a['jawabanData'];
    if (d is! Map || d.isEmpty) return false;
    for (final v in d.values) {
      if (v is String && v.trim().isNotEmpty) return true;
      if (v is num || v is bool) return true;
      if (v is List && v.isNotEmpty) return true;
      if (v is Map &&
          v.values.any((e) => e != null && e.toString().trim().isNotEmpty)) {
        return true;
      }
    }
    return false;
  }

  void _toggleDoubtful(Json q) {
    if (!editable) return;
    final current = _isDoubtful(q);
    edit(
      q,
      widget.tauzi
          ? {'ragu': !current}
          : {'rpiId': current ? null : 'RAGU'},
    );
  }

  Widget _navTileButton(BuildContext sheetContext, int i) {
    final q = qs[i];
    final current = i == index;
    final ragu = _isDoubtful(q);
    final done = _isAnswered(q);
    final hasQiraah = q['qiraahId'] != null || q['qiraah'] != null;
    final Color bg = ragu
        ? MarkazColors.warning.withValues(alpha: .16)
        : done
            ? MarkazColors.success.withValues(alpha: .16)
            : MarkazColors.surface;
    final Color border = current
        ? MarkazColors.ink
        : ragu
            ? MarkazColors.warning
            : done
                ? MarkazColors.success
                : MarkazColors.line;
    final Color fg = ragu
        ? MarkazColors.warning
        : done
            ? MarkazColors.success
            : MarkazColors.ink;

    return Stack(
      children: [
        SizedBox.expand(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: bg,
              foregroundColor: fg,
              side: BorderSide(color: border, width: current ? 2.2 : 1),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.pop(sheetContext);
              _goToQuestion(i);
            },
            child: Text(
              '${i + 1}',
              style: TextStyle(
                fontWeight: current ? FontWeight.bold : FontWeight.w700,
              ),
            ),
          ),
        ),
        if (widget.tauzi && hasQiraah)
          Positioned(
            top: 5,
            right: 5,
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: MarkazColors.ink,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }

  void _openQuestionNavigator() {
    final answeredCount = qs.where(_isAnswered).length;
    final doubtfulCount = qs.where(_isDoubtful).length;
    final unansweredCount = qs.length - answeredCount;
    final progress = qs.isEmpty ? 0.0 : answeredCount / qs.length;

    if (widget.tauzi) {
      final hasAnyQiraah =
          qs.any((q) => q['qiraahId'] != null || q['qiraah'] != null);
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Navigasi Soal',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: MarkazColors.ink,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: MarkazColors.tint,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: MarkazColors.gold),
                        ),
                        child: Text(
                          '$answeredCount / ${qs.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: MarkazColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      color: MarkazColors.success,
                      backgroundColor: MarkazColors.line,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: qs.length,
                    itemBuilder: (_, i) => _navTileButton(c, i),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    children: [
                      _legendDot('Terjawab ($answeredCount)', MarkazColors.success),
                      _legendDot(
                          'Ragu-ragu ($doubtfulCount)', MarkazColors.warning),
                      _legendDot(
                          'Belum Dijawab ($unansweredCount)', MarkazColors.muted),
                      if (hasAnyQiraah)
                        _legendDot('Soal Teks Qiraah', MarkazColors.ink),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      return;
    }

    // Kelompokkan nomor soal per Mapel & Jenis Soal untuk Ujian Usbu' (selaras SIAKAD web).
    final groups = <String, ({String title, List<int> indices})>{};
    for (var i = 0; i < qs.length; i++) {
      final q = qs[i];
      final mapel = q['namaMapel']?.toString().trim() ?? '';
      final tipe = _readableType(q['tipeSoal']);
      final key = '$mapel||$tipe';
      final title = mapel.isNotEmpty ? '$mapel · $tipe' : tipe;
      groups
          .putIfAbsent(key, () => (title: title, indices: <int>[]))
          .indices
          .add(i);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Navigasi soal (${qs.length} soal)',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    color: MarkazColors.success,
                    backgroundColor: MarkazColors.line,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _legendDot('Terjawab ($answeredCount)', MarkazColors.success),
                    _legendDot('Ragu ($doubtfulCount)', MarkazColors.warning),
                    _legendDot('Belum ($unansweredCount)', MarkazColors.muted),
                  ],
                ),
                const SizedBox(height: 16),
                for (final entry in groups.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, top: 4),
                    child: Text(
                      entry.title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MarkazColors.muted,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final i in entry.indices)
                        SizedBox(
                          width: 48,
                          height: 44,
                          child: _navTileButton(c, i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fontControlBar() => Container(
        decoration: BoxDecoration(
          color: MarkazColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: MarkazColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _fontStepBtn(
              'A-',
              enabled: _fontStepIndex > 0,
              onTap: () => setState(() => _fontStepIndex--),
            ),
            InkWell(
              onTap: () => setState(() => _fontStepIndex = 1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: const BoxDecoration(
                  border: Border.symmetric(
                    vertical: BorderSide(color: MarkazColors.line),
                  ),
                ),
                child: Text(
                  '${(examFontScale * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: MarkazColors.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            _fontStepBtn(
              'A+',
              enabled: _fontStepIndex < _fontSteps.length - 1,
              onTap: () => setState(() => _fontStepIndex++),
            ),
          ],
        ),
      );

  Widget _buildTauziHeader() {
    final answeredCount = qs.where(_isAnswered).length;
    return Material(
      color: MarkazColors.surface,
      elevation: 0,
      child: Container(
        decoration: const BoxDecoration(
          color: MarkazColors.surface,
          border: Border(bottom: BorderSide(color: MarkazColors.line)),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Tier 1: Brand bar ala SIAKAD Tauzi (tanpa nama/data santri)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: MarkazColors.gold,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'CBT',
                        style: TextStyle(
                          color: MarkazColors.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ujian Berbasis Komputer',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: MarkazColors.ink,
                            ),
                          ),
                          Text(
                            'Sistem Ujian Online Tauzi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: MarkazColors.muted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: MarkazColors.ivory,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _openQuestionNavigator,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 7),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: MarkazColors.line),
                          ),
                          child: const Icon(Icons.grid_view_rounded,
                              size: 18, color: MarkazColors.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Tier 2: Progress + font control (tanpa data identitas santri)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: const BoxDecoration(
                  color: MarkazColors.ivory,
                  border: Border(top: BorderSide(color: MarkazColors.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Progres $answeredCount / ${qs.length} terjawab',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: MarkazColors.ink,
                        ),
                      ),
                    ),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.15,
                      child: _fontControlBar(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExamHeader(Json q) {
    if (widget.tauzi) return _buildTauziHeader();

    final (secIdx, secTotal) = _sectionPosition(q);
    final rawMapel = q['namaMapel']?.toString().trim() ?? '';
    final mapelTitle = rawMapel.isNotEmpty ? rawMapel : 'Ujian Usbu\'i';
    final isMapelRtl = rawMapel.isNotEmpty && arabicText(rawMapel);
    final lowTime = remaining > 0 && remaining < 300;
    final timerStr =
        '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}';

    return Material(
      color: MarkazColors.surface,
      elevation: 0,
      child: Container(
        decoration: const BoxDecoration(
          color: MarkazColors.surface,
          border: Border(bottom: BorderSide(color: MarkazColors.line)),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Baris 1: Badge nomor bagian + Nama Mapel + Timer
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: MarkazColors.gold,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.2,
                        child: Text(
                          '$secIdx',
                          style: const TextStyle(
                            color: MarkazColors.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Directionality(
                            textDirection: isMapelRtl
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            child: Text(
                              mapelTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: isMapelRtl ? 'Amiri' : 'Roboto',
                                fontSize: isMapelRtl ? 18 : 15,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: MarkazColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Soal ${index + 1} dari ${qs.length}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: MarkazColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: lowTime
                            ? MarkazColors.danger
                            : MarkazColors.tint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: lowTime
                              ? MarkazColors.danger
                              : MarkazColors.gold,
                        ),
                      ),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.2,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 15,
                              color: lowTime ? Colors.white : MarkazColors.ink,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              timerStr,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color:
                                    lowTime ? Colors.white : MarkazColors.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Baris 2: Jenis Soal + Progres Bagian + Kontrol Font + Daftar Soal
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: const BoxDecoration(
                  color: MarkazColors.ivory,
                  border: Border(top: BorderSide(color: MarkazColors.line)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _readableType(q['tipeSoal']),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: MarkazColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: MarkazColors.tint,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: MarkazColors.gold),
                          ),
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.2,
                            child: Text(
                              '$secIdx / $secTotal',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: MarkazColors.ink,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.15,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _fontControlBar(),
                          Material(
                            color: MarkazColors.surface,
                            borderRadius: BorderRadius.circular(8),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _openQuestionNavigator,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: MarkazColors.line),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.grid_view_rounded,
                                        size: 15, color: MarkazColors.ink),
                                    SizedBox(width: 4),
                                    Text(
                                      'Daftar soal',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: MarkazColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fontStepBtn(String label,
      {required bool enabled, required VoidCallback onTap}) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: enabled ? MarkazColors.ink : MarkazColors.line,
          ),
        ),
      ),
    );
  }

  Widget _buildExamFooter(Json q) {
    final isRagu = _isDoubtful(q);
    final isLast = index >= qs.length - 1;

    return Container(
      decoration: const BoxDecoration(
        color: MarkazColors.surface,
        border: Border(top: BorderSide(color: MarkazColors.line)),
      ),
      child: SafeArea(
        top: false,
        bottom: widget.tauzi || keyboard.target == null,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed:
                        index == 0 ? null : () => _goToQuestion(index - 1),
                    child: const Text(
                      'Sebelumnya',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (widget.tauzi)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: _openQuestionNavigator,
                    icon: const Icon(Icons.grid_view_rounded, size: 16),
                    label: const Text('Daftar'),
                  )
                else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 44),
                      backgroundColor:
                          isRagu ? MarkazColors.tint : Colors.white,
                      foregroundColor:
                          isRagu ? MarkazColors.warning : MarkazColors.muted,
                      side: BorderSide(
                        color:
                            isRagu ? MarkazColors.warning : MarkazColors.line,
                        width: isRagu ? 1.5 : 1,
                      ),
                    ),
                    onPressed: editable ? () => _toggleDoubtful(q) : null,
                    icon: Icon(
                      isRagu ? Icons.flag_rounded : Icons.flag_outlined,
                      size: 16,
                    ),
                    label: const Text(
                      'Ragu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: localSaving
                        ? null
                        : () {
                            if (!isLast) {
                              _goToQuestion(index + 1);
                            } else {
                              confirm();
                            }
                          },
                    child: Text(
                      isLast
                          ? (widget.tauzi
                              ? 'Selesai Ujian'
                              : 'Selesaikan ujian')
                          : 'Selanjutnya',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legendDot(String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(fontSize: 12, color: MarkazColors.muted)),
        ],
      );

  /// Status simpan 1 baris dengan tinggi tetap agar halaman tidak naik-turun saat mengetik.
  Widget _buildFixedStatusStrip() {
    final answeredCount = qs.where(_isAnswered).length;
    return SizedBox(
      height: 22,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Row(
          children: [
            Icon(
              journal.pending || localSaving
                  ? Icons.sync_rounded
                  : Icons.cloud_done_outlined,
              size: 14,
              color: journal.pending
                  ? MarkazColors.warning
                  : MarkazColors.success,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Terjawab $answeredCount/${qs.length} · $saveLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: MarkazColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTauziPostSubmitView() {
    if (!journal.confirmed) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.cloud_upload_outlined,
              size: 48, color: MarkazColors.warning),
          const SizedBox(height: 16),
          Text('Mengirim Jawaban Tauzi’…',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text(
              'Jawaban dikunci dan sedang dikirim ke server untuk dinilai.'),
          const SizedBox(height: 12),
          Text(saveLabel),
          if (problem != null) ...[
            const SizedBox(height: 8),
            Text(problem!, style: const TextStyle(color: MarkazColors.danger)),
          ],
          const SizedBox(height: 16),
          FilledButton(
              onPressed: sending ? null : retryLocal,
              child: const Text('Coba kirim lagi')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: leave, child: const Text('Kembali')),
        ],
      );
    }

    if (_loadingTauziHasil && _tauziHasil == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Memuat nilai & kunci jawaban Tauzi’…'),
            ],
          ),
        ),
      );
    }

    if (_tauziHasil == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.task_alt_outlined,
              size: 48, color: MarkazColors.success),
          const SizedBox(height: 16),
          Text('Alhamdulillah, Selesai!',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(_tauziHasilError ??
              'Jawaban Tauzi’ sudah diterima server. Ketuk tombol di bawah untuk memuat nilai & kunci jawaban.'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loadingTauziHasil ? null : _fetchTauziHasil,
            child: const Text('Muat nilai & kunci jawaban'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: leave, child: const Text('Kembali')),
        ],
      );
    }

    final breakdown = rows(_tauziHasil!['breakdown']);
    final benarCount = breakdown.where((q) => q['isCorrect'] == true).length;
    final totalPages =
        breakdown.isEmpty ? 1 : (breakdown.length / _tauziHasilPerPage).ceil();
    final safePage = _tauziHasilPage.clamp(1, totalPages);
    final startIdx = (safePage - 1) * _tauziHasilPerPage;
    final pageItems = breakdown.skip(startIdx).take(_tauziHasilPerPage).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Column(
            children: [
              const CircleAvatar(
                radius: 28,
                backgroundColor: MarkazColors.tint,
                child: Icon(Icons.check_circle_rounded,
                    size: 36, color: MarkazColors.success),
              ),
              const SizedBox(height: 12),
              Text(
                'Alhamdulillah, Selesai!',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              const Text(
                'Berikut nilai Tahriri beserta kunci jawaban tes penempatan Anda.',
                style: TextStyle(fontSize: 13, color: MarkazColors.muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                decoration: BoxDecoration(
                  color: MarkazColors.tint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: MarkazColors.gold),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Flexible(
                      child: Column(
                        children: [
                          const Text(
                            'NILAI AKHIR',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: MarkazColors.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              val(_tauziHasil!['nilaiTahriri']),
                              style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w900,
                                color: MarkazColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 42, color: MarkazColors.line),
                    Flexible(
                      child: Column(
                        children: [
                          const Text(
                            'BENAR',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: MarkazColors.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$benarCount / ${breakdown.length}',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: MarkazColors.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: leave,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Kembali'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Rincian & Kunci Jawaban',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: MarkazColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < pageItems.length; i++)
          Builder(builder: (_) {
            final soal = pageItems[i];
            final nomor = soal['urutan'] ?? (startIdx + i + 1);
            final isRight = soal['isCorrect'] == true;
            final userAns = soal['userAnswerId'];
            final opts = rows(soal['jawabanList']);
            final qiraah = obj(soal['qiraah']);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: MarkazColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Soal #$nomor',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: MarkazColors.ink)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isRight
                                  ? MarkazColors.success
                                  : MarkazColors.danger)
                              .withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isRight ? 'Benar' : 'Salah',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isRight
                                ? MarkazColors.success
                                : MarkazColors.danger,
                          ),
                        ),
                      ),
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
                          _QuestionControls(this).rich(qiraah['teks'],
                              baseScale: 0.9),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _QuestionControls(this).rich(soal['pertanyaan']),
                  if (userAns == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Tidak dijawab',
                        style: TextStyle(
                          fontSize: 12,
                          color: MarkazColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  for (var optIdx = 0; optIdx < opts.length; optIdx++)
                    Builder(builder: (_) {
                      final o = opts[optIdx];
                      final isUser = o['id'] == userAns;
                      final isKey = o['isCorrect'] == true;
                      final Color bg = isKey
                          ? MarkazColors.success.withValues(alpha: .12)
                          : isUser
                              ? MarkazColors.danger.withValues(alpha: .10)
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
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${String.fromCharCode(65 + optIdx)}. ',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                                Expanded(
                                  child:
                                      _QuestionControls(this).rich(o['teks']),
                                ),
                              ],
                            ),
                            if (isKey || isUser) ...[
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (isKey)
                                    const Text('Kunci jawaban',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: MarkazColors.success)),
                                  if (isUser)
                                    Text('Jawaban Anda',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: isKey
                                                ? MarkazColors.success
                                                : MarkazColors.danger)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                ],
              ),
            );
          }),
        if (totalPages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton(
                onPressed: safePage <= 1
                    ? null
                    : () => setState(() => _tauziHasilPage = safePage - 1),
                child: const Text('Sebelumnya'),
              ),
              Text('Halaman $safePage / $totalPages',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: MarkazColors.muted)),
              OutlinedButton(
                onPressed: safePage >= totalPages
                    ? null
                    : () => setState(() => _tauziHasilPage = safePage + 1),
                child: const Text('Berikutnya'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildUsbuPostSubmitView() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.task_alt_outlined,
            size: 48, color: MarkazColors.success),
        const SizedBox(height: 16),
        Text(
            journal.confirmed
                ? 'Jawaban diterima server'
                : 'Pengerjaan selesai',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(journal.needsReview
            ? 'Jawaban tersimpan di server dan memerlukan pemeriksaan pengawas karena diterima setelah batas waktu atau sesi ditutup.'
            : 'Jawaban dikunci dan tidak dapat diubah lagi.'),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MarkazColors.tint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.gold, width: 1.4),
          ),
          child: const Row(
            children: [
              Icon(Icons.hourglass_top_rounded,
                  size: 20, color: MarkazColors.warning),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Silakan tunggu hasil taqwim untuk melihat nilai.',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: MarkazColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(saveLabel),
        if (problem != null) ...[
          const SizedBox(height: 8),
          Text(problem!, style: const TextStyle(color: MarkazColors.danger)),
        ],
        const SizedBox(height: 16),
        if (!journal.confirmed)
          FilledButton(
              onPressed: sending ? null : retryLocal,
              child: const Text('Coba kirim lagi')),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: leave, child: const Text('Kembali ke daftar ujian')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = qs.elementAtOrNull(index);
    final activeQuestion = ready && !journal.sealed && q != null;
    final qiraah = q != null && widget.tauzi ? obj(q['qiraah']) : const {};
    final qiraahTitle = val(qiraah['judul']).trim();

    return PopScope(
        canPop: leaving || (!initializing && !ready),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            if (ready && journal.sealed) {
              leave();
            } else if (ready) {
              confirm();
            }
          }
        },
        child: Scaffold(
            backgroundColor: MarkazColors.ivory,
            appBar: activeQuestion
                ? null
                : AppBar(
                    automaticallyImplyLeading: false,
                    title:
                        Text(widget.tauzi ? 'Tauzi’ Fushul' : 'Ujian Usbu\'i'),
                  ),
            bottomNavigationBar: activeQuestion
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildExamFooter(q),
                      if (!widget.tauzi) ExamKeyboard(controller: keyboard),
                    ],
                  )
                : null,
            body: !ready
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          if (initializing) const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(
                            problem ??
                                'Menyiapkan penyimpanan dan mode ujian…',
                            textAlign: TextAlign.center,
                          ),
                          if (!initializing)
                            TextButton(
                                onPressed: leave, child: const Text('Kembali'))
                        ])))
                : journal.sealed
                    ? (widget.tauzi
                        ? _buildTauziPostSubmitView()
                        : _buildUsbuPostSubmitView())
                    : q == null
                        ? const Center(child: Text('Belum ada soal.'))
                        : Column(
                            children: [
                              _buildExamHeader(q),
                              Expanded(
                                child: ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(14, 12, 14, 24),
                                  children: [
                                    // Status 1 baris tinggi tetap agar halaman tidak naik-turun
                                    _buildFixedStatusStrip(),
                                    const SizedBox(height: 10),
                                    if (monitoredOnly && warningBanner == null)
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 10),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: MarkazColors.tint,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: MarkazColors.gold),
                                        ),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.shield_outlined,
                                                size: 16,
                                                color: MarkazColors.warning),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Mode pengawasan aktif — jangan keluar aplikasi atau membuka layar terpisah selama ujian.',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: MarkazColors.ink,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (warningBanner != null) ...[
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 12),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: MarkazColors.danger
                                              .withValues(alpha: .1),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: MarkazColors.danger
                                                .withValues(alpha: .4),
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Icon(
                                              Icons.warning_amber_rounded,
                                              color: MarkazColors.danger,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                warningBanner!,
                                                style: const TextStyle(
                                                  color: MarkazColors.danger,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    if (problem != null)
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 10),
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: MarkazColors.danger
                                              .withValues(alpha: .08),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(problem!,
                                            style: const TextStyle(
                                                color: MarkazColors.danger,
                                                fontSize: 12.5)),
                                      ),
                                    if (journal.persistenceError != null)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: FilledButton(
                                            onPressed: retryLocal,
                                            child: const Text(
                                                'Coba simpan lokal lagi')),
                                      ),
                                    if (widget.tauzi) ...[
                                      // Kartu Tauzi bergaya SIAKAD (header SOAL NOMOR + Ragu-ragu, Teks Qiraah, Soal, Opsi)
                                      Container(
                                        decoration: BoxDecoration(
                                          color: MarkazColors.surface,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                              color: MarkazColors.line),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 10),
                                              decoration: const BoxDecoration(
                                                color: MarkazColors.ivory,
                                                border: Border(
                                                  bottom: BorderSide(
                                                      color: MarkazColors.line),
                                                ),
                                              ),
                                              child: MediaQuery.withClampedTextScaling(
                                                maxScaleFactor: 1.2,
                                                child: Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        'SOAL NOMOR ${index + 1} / ${qs.length}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color:
                                                              MarkazColors.ink,
                                                          letterSpacing: 0.3,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      onTap: editable
                                                          ? () =>
                                                              _toggleDoubtful(q)
                                                          : null,
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 10,
                                                                vertical: 5),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: _isDoubtful(q)
                                                              ? MarkazColors
                                                                  .tint
                                                              : MarkazColors
                                                                  .surface,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                          border: Border.all(
                                                            color: _isDoubtful(
                                                                    q)
                                                                ? MarkazColors
                                                                    .warning
                                                                : MarkazColors
                                                                    .line,
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Icon(
                                                              _isDoubtful(q)
                                                                  ? Icons
                                                                      .flag_rounded
                                                                  : Icons
                                                                      .flag_outlined,
                                                              size: 14,
                                                              color: _isDoubtful(
                                                                      q)
                                                                  ? MarkazColors
                                                                      .warning
                                                                  : MarkazColors
                                                                      .muted,
                                                            ),
                                                            const SizedBox(
                                                                width: 5),
                                                            Text(
                                                              'Ragu-ragu',
                                                              style: TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: _isDoubtful(
                                                                        q)
                                                                    ? MarkazColors
                                                                        .warning
                                                                    : MarkazColors
                                                                        .muted,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            Padding(
                                              padding: const EdgeInsets.all(14),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  if (qiraah.isNotEmpty) ...[
                                                    Container(
                                                      margin:
                                                          const EdgeInsets.only(
                                                              bottom: 14),
                                                      padding:
                                                          const EdgeInsets.all(
                                                              12),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            MarkazColors.tint,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                        border: Border.all(
                                                            color: MarkazColors
                                                                .gold),
                                                      ),
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          Wrap(
                                                            spacing: 8,
                                                            runSpacing: 4,
                                                            alignment:
                                                                WrapAlignment
                                                                    .spaceBetween,
                                                            crossAxisAlignment:
                                                                WrapCrossAlignment
                                                                    .center,
                                                            children: [
                                                              Container(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                        horizontal:
                                                                            8,
                                                                        vertical:
                                                                            3),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: MarkazColors
                                                                      .gold,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                          6),
                                                                ),
                                                                child: Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    const Icon(
                                                                        Icons
                                                                            .menu_book_outlined,
                                                                        size:
                                                                            13,
                                                                        color: MarkazColors
                                                                            .ink),
                                                                    const SizedBox(
                                                                        width:
                                                                            5),
                                                                    Text(
                                                                      qiraahTitle.isNotEmpty &&
                                                                              qiraahTitle != '—'
                                                                          ? qiraahTitle
                                                                          : 'Teks Qiraah',
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            11,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                        color: MarkazColors
                                                                            .ink,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                              if (q['qiraahGroupTotal']
                                                                      is num &&
                                                                  (q['qiraahGroupTotal']
                                                                          as num) >
                                                                      1)
                                                                Text(
                                                                  'Pertanyaan ${q['qiraahGroupPos']} dari ${q['qiraahGroupTotal']} pada bacaan ini',
                                                                  style:
                                                                      const TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color: MarkazColors
                                                                        .warning,
                                                                  ),
                                                                ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                              height: 8),
                                                          rich(qiraah['teks']),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  Container(
                                                    margin:
                                                        const EdgeInsets.only(
                                                            bottom: 14),
                                                    padding:
                                                        const EdgeInsets.all(
                                                            14),
                                                    decoration: BoxDecoration(
                                                      color: MarkazColors.ivory,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      border: Border.all(
                                                          color: MarkazColors
                                                              .line),
                                                    ),
                                                    child: rich(
                                                      q['pertanyaan'],
                                                      baseScale:
                                                          examFontScale * 1.06,
                                                    ),
                                                  ),
                                                  AbsorbPointer(
                                                    absorbing: !editable,
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: controls(q),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ] else ...[
                                      // Kartu Arah Pengerjaan (perintah)
                                      if (q['perintah'] != null &&
                                          q['perintah']
                                              .toString()
                                              .trim()
                                              .isNotEmpty)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 12),
                                          decoration: BoxDecoration(
                                            color: MarkazColors.tint,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: MarkazColors.gold,
                                              width: 1.4,
                                            ),
                                          ),
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(
                                                      Icons
                                                          .info_outline_rounded,
                                                      size: 15,
                                                      color:
                                                          MarkazColors.warning),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      'Arah Pengerjaan · ${_readableType(q['tipeSoal'])}',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: MarkazColors
                                                            .warning,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              rich(q['perintah']),
                                            ],
                                          ),
                                        ),
                                      // Kartu Bacaan Induk (Qiro'ah) Usbu'
                                      if (q['grupSoalId'] != null)
                                        for (final parent in qs.where(
                                            (p) => id(p) == q['grupSoalId']))
                                          Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 12),
                                            decoration: BoxDecoration(
                                              color: MarkazColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: MarkazColors.gold,
                                                width: 1.4,
                                              ),
                                            ),
                                            padding: const EdgeInsets.all(14),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                const Row(
                                                  children: [
                                                    Icon(
                                                        Icons
                                                            .menu_book_outlined,
                                                        size: 16,
                                                        color: MarkazColors
                                                            .warning),
                                                    SizedBox(width: 6),
                                                    Text(
                                                      'Teks Bacaan',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: MarkazColors
                                                            .warning,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                if (parent['gambarUrl'] != null)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 10),
                                                    child: ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      child: Image.network(
                                                        widget.api.origin
                                                            .resolve(parent[
                                                                'gambarUrl'])
                                                            .toString(),
                                                        errorBuilder:
                                                            (_, __, ___) =>
                                                                const Text(
                                                                    'Gambar belum termuat.'),
                                                      ),
                                                    ),
                                                  ),
                                                rich(parent['pertanyaan']),
                                              ],
                                            ),
                                          ),
                                      // Kartu Pertanyaan Utama Usbu'
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 14),
                                        decoration: BoxDecoration(
                                          color: MarkazColors.surface,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                              color: MarkazColors.line),
                                        ),
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (q['gambarUrl'] != null)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 12),
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  child: InteractiveViewer(
                                                    child: Image.network(
                                                      widget.api.origin
                                                          .resolve(
                                                              q['gambarUrl'])
                                                          .toString(),
                                                      errorBuilder: (_, __,
                                                              ___) =>
                                                          const Text(
                                                              'Gambar belum termuat. Periksa koneksi.'),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            rich(q['pertanyaan']),
                                          ],
                                        ),
                                      ),
                                      // Area Jawaban per Jenis Soal Usbu'
                                      AbsorbPointer(
                                        absorbing: !editable,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: controls(q),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          )));
  }
}
