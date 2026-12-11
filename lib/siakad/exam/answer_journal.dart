import 'dart:convert';
import 'dart:math';
import '../api.dart';

/// Durable, ordered snapshots. Acknowledgements never erase a newer revision.
class AnswerJournal {
  AnswerJournal({required this.key, required this.read, required this.write});
  final String key;
  final Future<String?> Function(String) read;
  final Future<void> Function(String, String) write;
  Json answers = {}, exam = {};
  String clientId = List.generate(24,
          (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();
  int revision = 0, acknowledged = -1;
  String? reason;
  bool confirmed = false;
  bool needsReview = false;
  bool restoredFromDisk = false;
  String? persistenceError;
  Future<void> _tail = Future.value();
  bool get sealed => reason != null;
  bool get pending => revision > acknowledged || (sealed && !confirmed);

  static String storageKey(String origin, String owner, String session) =>
      'siakad.exam.v2.${Uri.encodeComponent(origin)}.${Uri.encodeComponent(owner)}.${Uri.encodeComponent(session)}';
  Future<void> restore(Json initialAnswers, Json initialExam) async {
    final raw = await read(key);
    if (raw == null) {
      restoredFromDisk = false;
      answers = obj(jsonDecode(jsonEncode(initialAnswers)));
      exam = initialExam;
      await persist();
      return;
    }
    restoredFromDisk = true;
    final saved = obj(jsonDecode(raw));
    if (saved['schema'] != 2 || saved['answers'] is! Map) {
      throw const FormatException(
          'Draf lokal tidak dapat dibaca. Jangan hapus data aplikasi; hubungi pengawas.');
    }
    clientId = saved['clientId'] as String;
    answers = obj(saved['answers']);
    exam = obj(saved['exam']);
    revision = saved['revision'] as int;
    acknowledged = saved['acknowledged'] as int;
    reason = saved['reason'] as String?;
    confirmed = saved['confirmed'] == true;
    needsReview = saved['needsReview'] == true;
  }

  static bool _hasValue(Json a) {
    if (a['opsiId'] != null || a['jawabanId'] != null) return true;
    final t = a['jawabanTeks']?.toString().trim() ?? '';
    if (t.isNotEmpty) return true;
    final d = a['jawabanData'];
    if (d is Map && d.isNotEmpty) {
      for (final v in d.values) {
        if (v is String && v.trim().isNotEmpty) return true;
        if (v is num || v is bool) return true;
        if (v is List && v.isNotEmpty) return true;
        if (v is Map &&
            v.values.any((e) => e != null && e.toString().trim().isNotEmpty)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Lanjutkan sesi yang diizinkan pengajar dari SIAKAD: buka segel lokal,
  /// pertahankan urutan soal & opsi awal (tanpa mengacak ulang), gabungkan
  /// jawaban lokal yang sudah ada, dan perbarui tenggat waktu dari server.
  Future<void> resumeAuthorized({
    required Json freshExam,
    required Json serverAnswers,
  }) {
    final savedQuestions = rows(exam['soal']);
    final incomingQuestions = rows(freshExam['soal']);
    final List<Json> orderedQuestions;

    if (savedQuestions.isNotEmpty && incomingQuestions.isNotEmpty) {
      final incomingById = <String, Json>{
        for (final q in incomingQuestions)
          if (q['soalId'] != null) q['soalId'].toString(): obj(q),
      };
      final used = <String>{};
      orderedQuestions = <Json>[];
      for (final oldQ in savedQuestions) {
        final qId = oldQ['soalId']?.toString();
        if (qId != null && incomingById.containsKey(qId)) {
          final mergedQ = obj(incomingById[qId]);
          final oldOpts = rows(oldQ['opsiList']);
          final incOpts = rows(mergedQ['opsiList']);
          if (oldOpts.isNotEmpty && incOpts.isNotEmpty) {
            final incOptById = <String, Json>{
              for (final o in incOpts)
                if (o['id'] != null) o['id'].toString(): obj(o),
            };
            final usedOpts = <String>{};
            final orderedOpts = <Json>[];
            for (final oo in oldOpts) {
              final oid = oo['id']?.toString();
              if (oid != null && incOptById.containsKey(oid)) {
                orderedOpts.add(incOptById[oid]!);
                usedOpts.add(oid);
              }
            }
            for (final io in incOpts) {
              final oid = io['id']?.toString();
              if (oid == null || !usedOpts.contains(oid)) {
                orderedOpts.add(io);
              }
            }
            mergedQ['opsiList'] = orderedOpts;
          }
          orderedQuestions.add(mergedQ);
          used.add(qId);
        }
      }
      for (final incQ in incomingQuestions) {
        final qId = incQ['soalId']?.toString();
        if (qId == null || !used.contains(qId)) {
          orderedQuestions.add(obj(incQ));
        }
      }
    } else {
      orderedQuestions =
          incomingQuestions.isNotEmpty ? incomingQuestions : savedQuestions;
    }

    for (final entry in serverAnswers.entries) {
      final localAns = obj(answers[entry.key]);
      final srvAns = obj(entry.value);
      if (!_hasValue(localAns) && _hasValue(srvAns)) {
        answers[entry.key] = obj(jsonDecode(jsonEncode(srvAns)));
      }
    }

    exam = {
      ...freshExam,
      'soal': orderedQuestions,
      'running': false,
    };
    reason = null;
    confirmed = false;
    needsReview = false;
    return persist();
  }

  Future<void> edit(String question, Json change) {
    if (sealed) throw StateError('Jawaban sudah dikunci.');
    answers[question] = {...obj(answers[question]), ...change};
    revision++;
    return persist();
  }

  Future<void> seal(String why) {
    if (!sealed) {
      reason = why;
      revision++;
    }
    return persist();
  }

  Json snapshot() => obj(jsonDecode(jsonEncode({
        'clientId': clientId,
        'revision': revision,
        'answers': answers,
        'reason': reason,
      })));
  Future<void> acknowledge(int sentRevision,
      {required bool finalized, bool review = false}) async {
    if (sentRevision > revision)
      throw StateError('Konfirmasi revisi tidak valid.');
    if (sentRevision > acknowledged) acknowledged = sentRevision;
    if (finalized && sentRevision == revision && sealed) confirmed = true;
    needsReview = needsReview || review;
    await persist();
  }

  Future<void> persist() {
    final payload = jsonEncode({
      'schema': 2,
      'answers': answers,
      'exam': exam,
      'clientId': clientId,
      'revision': revision,
      'acknowledged': acknowledged,
      'reason': reason,
      'confirmed': confirmed,
      'needsReview': needsReview
    });
    final operation = _tail.catchError((_) {}).then((_) => write(key, payload));
    _tail = operation;
    // Attach a handler immediately; callers still receive the failure.
    return operation.then((_) {
      persistenceError = null;
    }, onError: (Object e) {
      persistenceError =
          'Penyimpanan perangkat gagal. Coba simpan lagi sebelum melanjutkan.';
      throw e;
    });
  }

  Future<void> get settled => _tail;
}
