import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../services/api_service.dart';
import '../services/feature_guide_service.dart';
import '../theme/markaz_theme.dart';
import '../widgets/feature_guide_sheet.dart';
import '../widgets/markaz_components.dart';

const kBgDark = MarkazColors.surface;
const kBgCard = MarkazColors.surface;
const kBgCard2 = MarkazColors.ivory;
const kGold = MarkazColors.gold;
const kGoldLight = MarkazColors.ink;
const kGoldDark = MarkazColors.warning;
const kGoldDim = MarkazColors.tint;
const kTextPri = MarkazColors.ink;
const kTextSec = MarkazColors.muted;

typedef _ParsedAgendaDates = ({
  DateTime? startDt,
  DateTime? endDt,
  DateTime? startDate,
  DateTime? endDate,
});

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    this.now,
    this.fetchAgenda,
  });

  final DateTime Function()? now;
  final Future<Map<String, dynamic>?> Function(int month, int year)?
      fetchAgenda;

  static _ParsedAgendaDates _parseAgendaDates(Map agenda) {
    final startRaw = agenda['instanceDate'] ?? agenda['waktuMulai'];
    if (startRaw is! String || startRaw.isEmpty) {
      return (startDt: null, endDt: null, startDate: null, endDate: null);
    }
    final startDt = DateTime.tryParse(startRaw)?.toLocal();
    if (startDt == null) {
      return (startDt: null, endDt: null, startDate: null, endDate: null);
    }

    final endRaw = agenda['instanceWaktuSelesai'] ?? agenda['waktuSelesai'];
    final parsedEnd = endRaw is String && endRaw.isNotEmpty
        ? DateTime.tryParse(endRaw)?.toLocal()
        : null;

    final startDate = DateTime(startDt.year, startDt.month, startDt.day);
    var endDate = parsedEnd == null
        ? startDate
        : DateTime(parsedEnd.year, parsedEnd.month, parsedEnd.day);
    if (endDate.isBefore(startDate)) {
      endDate = startDate;
    }

    final validEndDt =
        parsedEnd != null && !parsedEnd.isBefore(startDt) ? parsedEnd : null;

    return (
      startDt: startDt,
      endDt: validEndDt,
      startDate: startDate,
      endDate: endDate,
    );
  }

  /// Hitung rentang periode Duf'ah berjalan: tanggal 7 bulan awal sampai
  /// tanggal 6 bulan berikutnya.
  static ({DateTime start, DateTime end}) dufahPeriodFor(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (today.day >= 7) {
      return (
        start: DateTime(today.year, today.month, 7),
        end: DateTime(today.year, today.month + 1, 6),
      );
    }
    return (
      start: DateTime(today.year, today.month - 1, 7),
      end: DateTime(today.year, today.month, 6),
    );
  }

  static bool isInDufahPeriod(DateTime day, DateTime start, DateTime end) {
    final target = DateTime(day.year, day.month, day.day);
    return !target.isBefore(start) && !target.isAfter(end);
  }

  /// Filter agenda untuk tanggal tertentu.
  /// Jika tanggal selesai di server lebih awal dari tanggal mulai (kesalahan input),
  /// agenda tetap ditampilkan pada tanggal mulainya agar tidak hilang.
  static List<dynamic> eventsForDay(List<dynamic> agendas, DateTime day) {
    final targetDate = DateTime(day.year, day.month, day.day);
    return agendas.where((agenda) {
      if (agenda is! Map) return false;
      final parsed = _parseAgendaDates(agenda);
      if (parsed.startDate == null || parsed.endDate == null) return false;
      return !targetDate.isBefore(parsed.startDate!) &&
          !targetDate.isAfter(parsed.endDate!);
    }).toList();
  }

  static bool matchesDay(dynamic agenda, DateTime day) {
    if (agenda is! Map) return false;
    final parsed = _parseAgendaDates(agenda);
    if (parsed.startDate == null || parsed.endDate == null) return false;
    final targetDate = DateTime(day.year, day.month, day.day);
    return !targetDate.isBefore(parsed.startDate!) &&
        !targetDate.isAfter(parsed.endDate!);
  }

  /// Saring agenda yang masuk dalam rentang periode Duf'ah [start..end],
  /// hilangkan duplikat gabungan 2 bulan, dan urutkan secara kronologis.
  static List<dynamic> eventsInDufah(
    List<dynamic> agendas,
    DateTime start,
    DateTime end,
  ) {
    final startOnly = DateTime(start.year, start.month, start.day);
    final endOnly = DateTime(end.year, end.month, end.day);
    final seen = <String>{};
    final result = <Map>[];

    for (final raw in agendas) {
      if (raw is! Map) continue;
      final parsed = _parseAgendaDates(raw);
      if (parsed.startDate == null || parsed.endDate == null) continue;
      if (parsed.endDate!.isBefore(startOnly) ||
          parsed.startDate!.isAfter(endOnly)) {
        continue;
      }

      final startStamp = raw['instanceDate'] ?? raw['waktuMulai'] ?? '';
      final dedupKey = '${raw['id'] ?? ''}|$startStamp|${raw['judul'] ?? ''}';
      if (!seen.add(dedupKey)) continue;
      result.add(raw);
    }

    result.sort((a, b) {
      final pa = _parseAgendaDates(a).startDt;
      final pb = _parseAgendaDates(b).startDt;
      if (pa != null && pb != null) {
        final cmp = pa.compareTo(pb);
        if (cmp != 0) return cmp;
      }
      return (a['judul']?.toString() ?? '')
          .compareTo(b['judul']?.toString() ?? '');
    });
    return result;
  }

  /// Mengembalikan `true` bila tanggal dan jam kegiatan sudah terlewati oleh [now].
  static bool isAgendaPassed(Map agenda, DateTime now) {
    final parsed = _parseAgendaDates(agenda);
    if (parsed.startDate == null || parsed.endDate == null) return false;

    final today = DateTime(now.year, now.month, now.day);
    final endDate = parsed.endDate!;
    if (endDate.isBefore(today)) return true;
    if (endDate.isAfter(today)) return false;

    // Tanggal berakhir == hari ini: cek jam selesai / mulai.
    final cutoff = parsed.endDt ?? parsed.startDt;
    if (cutoff == null) return false;
    return now.isAfter(cutoff);
  }

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver {
  final CalendarFormat _calendarFormat = CalendarFormat.month;
  late DateTime _focusedDay;
  DateTime? _selectedDay;

  bool _isLoading = false;
  bool _failed = false;
  int _request = 0;
  List<dynamic> _agendas = [];
  List<GlobalKey> _itemKeys = [];

  DateTime get _currentNow => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focusedDay = _currentNow;
    _selectedDay = _focusedDay;
    _fetchDufahAgenda();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
            showFeatureGuideOnceIfNeeded(context, FeatureGuideId.calendar));
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _fetchDufahAgenda();
    }
  }

  Future<void> _fetchDufahAgenda() async {
    final request = ++_request;
    final current = _currentNow;
    final period = CalendarScreen.dufahPeriodFor(current);

    setState(() {
      _isLoading = true;
      _failed = false;
    });

    final loader = widget.fetchAgenda ??
        (int month, int year) => ApiService.getAgenda(month: month, year: year);

    final queries = <(int, int)>[
      (period.start.month, period.start.year),
      if (period.end.month != period.start.month ||
          period.end.year != period.start.year)
        (period.end.month, period.end.year),
    ];

    final responses = await Future.wait([
      for (final q in queries) loader(q.$1, q.$2),
    ]);

    if (!mounted || request != _request) return;

    final anySuccess = responses.any((r) => r != null && r['success'] == true);
    if (anySuccess) {
      final combined = <dynamic>[];
      for (final res in responses) {
        if (res != null && res['success'] == true && res['data'] is List) {
          combined.addAll(res['data'] as List<dynamic>);
        }
      }
      final scoped = CalendarScreen.eventsInDufah(
        combined,
        period.start,
        period.end,
      );
      setState(() {
        _agendas = scoped;
        _itemKeys = List<GlobalKey>.generate(scoped.length, (_) => GlobalKey());
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _failed = true;
        _agendas = [];
        _itemKeys = [];
      });
    }
  }

  List<dynamic> _getEventsForDay(DateTime day) =>
      CalendarScreen.eventsForDay(_agendas, day);

  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    setState(() {
      _selectedDay = selectedDay;
      _focusedDay = focusedDay;
    });

    final idx = _agendas.indexWhere(
      (event) => CalendarScreen.matchesDay(event, selectedDay),
    );
    if (idx >= 0 && idx < _itemKeys.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _itemKeys[idx].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: 0.15,
          );
        }
      });
    }
  }

  void _onPageChanged(DateTime focusedDay) {
    setState(() => _focusedDay = focusedDay);
  }

  String _formatDatePill(Map event) {
    final parsed = CalendarScreen._parseAgendaDates(event);
    final start = parsed.startDate;
    final end = parsed.endDate;
    if (start == null) return '';
    final fmtDay = DateFormat('EEE, d MMM', 'id_ID');
    if (end != null && !isSameDay(start, end)) {
      return '${DateFormat('d MMM', 'id_ID').format(start)} – ${DateFormat('d MMM', 'id_ID').format(end)}';
    }
    return fmtDay.format(start);
  }

  Widget _buildCalendarCell(
    DateTime day, {
    required ({DateTime start, DateTime end}) period,
    required bool isToday,
    required bool isSelected,
    required bool isOutside,
  }) {
    final inPeriod =
        CalendarScreen.isInDufahPeriod(day, period.start, period.end);
    final isWeekend =
        day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;

    BoxDecoration? decoration;
    TextStyle textStyle;

    if (isSelected) {
      decoration = const BoxDecoration(
        color: kGold,
        shape: BoxShape.circle,
      );
      textStyle = const TextStyle(
        color: MarkazColors.ink,
        fontWeight: FontWeight.bold,
      );
    } else if (isToday) {
      decoration = BoxDecoration(
        color: inPeriod ? kGold.withValues(alpha: 0.25) : kBgCard2,
        shape: BoxShape.circle,
        border: Border.all(color: MarkazColors.ink, width: 1.2),
      );
      textStyle = const TextStyle(
        color: MarkazColors.ink,
        fontWeight: FontWeight.bold,
      );
    } else if (inPeriod) {
      decoration = BoxDecoration(
        color: kGold.withValues(alpha: isOutside ? 0.14 : 0.24),
        shape: BoxShape.circle,
      );
      textStyle = TextStyle(
        color: isWeekend ? MarkazColors.danger : MarkazColors.ink,
        fontWeight: isOutside ? FontWeight.w500 : FontWeight.w600,
      );
    } else {
      textStyle = TextStyle(
        color: isOutside
            ? kTextSec.withValues(alpha: 0.55)
            : (isWeekend ? MarkazColors.danger : kTextSec),
      );
    }

    return Center(
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: decoration,
        child: Text('${day.day}', style: textStyle),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentNow = _currentNow;
    final period = CalendarScreen.dufahPeriodFor(currentNow);

    return Scaffold(
      backgroundColor: kBgDark,
      appBar: AppBar(
        title: const Text('Kalender Agenda',
            style: TextStyle(color: kGoldLight, fontWeight: FontWeight.bold)),
        backgroundColor: kBgCard,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: MarkazColors.ink),
        actions: [
          IconButton(
            tooltip: 'Panduan kalender',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () =>
                showFeatureGuideSheet(context, FeatureGuideId.calendar),
          ),
          IconButton(
            tooltip: 'Muat ulang agenda',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isLoading ? null : _fetchDufahAgenda,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchDufahAgenda,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Container(
              color: kBgCard,
              padding: const EdgeInsets.only(bottom: 8),
              child: TableCalendar(
                firstDay: DateTime.utc(2020, 1, 1),
                lastDay: DateTime.utc(2030, 12, 31),
                focusedDay: _focusedDay,
                calendarFormat: _calendarFormat,
                availableCalendarFormats: const {
                  CalendarFormat.month: 'Bulan',
                },
                eventLoader: _getEventsForDay,
                rowHeight: MediaQuery.textScalerOf(context).scale(48),
                daysOfWeekHeight: MediaQuery.textScalerOf(context).scale(24),
                locale: 'id_ID',
                selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                onDaySelected: _onDaySelected,
                onPageChanged: _onPageChanged,
                daysOfWeekStyle: const DaysOfWeekStyle(
                  weekdayStyle: TextStyle(color: kTextSec),
                  weekendStyle: TextStyle(color: MarkazColors.danger),
                ),
                headerStyle: const HeaderStyle(
                  formatButtonVisible: false,
                  titleCentered: true,
                  titleTextStyle:
                      TextStyle(color: MarkazColors.ink, fontSize: 18),
                  leftChevronIcon:
                      Icon(Icons.chevron_left, color: MarkazColors.ink),
                  rightChevronIcon:
                      Icon(Icons.chevron_right, color: MarkazColors.ink),
                ),
                calendarBuilders: CalendarBuilders(
                  defaultBuilder: (_, day, __) => _buildCalendarCell(
                    day,
                    period: period,
                    isToday: false,
                    isSelected: false,
                    isOutside: false,
                  ),
                  outsideBuilder: (_, day, __) => _buildCalendarCell(
                    day,
                    period: period,
                    isToday: false,
                    isSelected: false,
                    isOutside: true,
                  ),
                  todayBuilder: (_, day, __) => _buildCalendarCell(
                    day,
                    period: period,
                    isToday: true,
                    isSelected: false,
                    isOutside: false,
                  ),
                  selectedBuilder: (_, day, __) => _buildCalendarCell(
                    day,
                    period: period,
                    isToday: isSameDay(day, currentNow),
                    isSelected: true,
                    isOutside: false,
                  ),
                ),
                calendarStyle: const CalendarStyle(
                  markersMaxCount: 1,
                  markerDecoration: BoxDecoration(
                      color: MarkazColors.ink, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Agenda Duf\'ah Ini',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _failed
                      ? MarkazState(
                          title: 'Agenda belum dapat dimuat',
                          message: 'Periksa koneksi lalu coba lagi.',
                          pose: MascotPose.help,
                          onAction: _fetchDufahAgenda)
                      : _agendas.isEmpty
                          ? const MarkazState(
                              title: 'Belum ada agenda',
                              message:
                                  'Tidak ada kegiatan tercatat pada periode Duf\'ah ini.')
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 4),
                              child: Column(
                                children: [
                                  for (var index = 0;
                                      index < _agendas.length;
                                      index++)
                                    _buildAgendaCard(
                                      context,
                                      _agendas[index],
                                      index,
                                      currentNow,
                                    ),
                                ],
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgendaCard(
    BuildContext context,
    dynamic rawEvent,
    int index,
    DateTime currentNow,
  ) {
    final event = rawEvent is Map ? rawEvent : <String, dynamic>{};
    final parsed = CalendarScreen._parseAgendaDates(event);
    final startDt = parsed.startDt;
    final endDt = parsed.endDt;

    final startTime =
        startDt != null ? DateFormat('HH:mm').format(startDt) : '';
    final endTime = endDt != null ? DateFormat('HH:mm').format(endDt) : '';
    final timeText = startTime.isEmpty
        ? 'Waktu belum diatur'
        : endTime.isNotEmpty
            ? '$startTime - $endTime WIB'
            : '$startTime WIB';
    final rawDesc = event['deskripsi']?.toString().trim() ?? '';
    final descText = rawDesc.isNotEmpty ? rawDesc : 'Tanpa deskripsi';
    final dateText = _formatDatePill(event);

    final passed = CalendarScreen.isAgendaPassed(event, currentNow);
    final highlighted = _selectedDay != null &&
        CalendarScreen.matchesDay(event, _selectedDay!);

    final cardColor = passed
        ? const Color(0xFFF1F1EF)
        : highlighted
            ? MarkazColors.tint
            : kBgCard2;
    final titleColor = passed ? Colors.grey.shade600 : kTextPri;
    final subColor = passed ? Colors.grey.shade500 : kTextSec;
    final accentColor = passed ? Colors.grey.shade600 : MarkazColors.ink;
    final borderColor = highlighted && !passed
        ? kGold
        : passed
            ? Colors.grey.shade300
            : kGold.withValues(alpha: 0.2);

    return KeyedSubtree(
      key: index < _itemKeys.length ? _itemKeys[index] : null,
      child: Card(
        color: cardColor,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: borderColor,
            width: highlighted && !passed ? 1.8 : 1,
          ),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: passed
                  ? Colors.grey.shade300.withValues(alpha: 0.6)
                  : kGold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.event_note, color: accentColor),
          ),
          title: Text(
            event['judul']?.toString().trim() ?? 'Agenda',
            style: TextStyle(
              color: titleColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (dateText.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  dateText,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                descText,
                style: TextStyle(color: subColor, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.access_time, size: 14, color: accentColor),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      timeText,
                      style: TextStyle(color: accentColor, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
