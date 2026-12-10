part of '../exam.dart';

extension _QuestionControls on _Exam {
  static const List<Color> _relasiPalette = [
    Color(0xFFD97706),
    Color(0xFF2563EB),
    Color(0xFF15803D),
    Color(0xFFBE185D),
    Color(0xFF7C3AED),
    Color(0xFF0F766E),
  ];

  Color _parseColor(dynamic raw, Color fallback) {
    if (raw is! String) return fallback;
    final clean = raw.replaceFirst('#', '').trim();
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }

  Widget _infoStrip(String badgeText, String message) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: MarkazColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MarkazColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: MarkazColors.gold,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badgeText,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: MarkazColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: MarkazColors.muted,
                ),
              ),
            ),
          ],
        ),
      );

  Widget rich(dynamic v, {double? baseScale}) {
    final text = v?.toString() ?? '';
    final rtl = arabicText(text.replaceAll(RegExp(r'<[^>]*>'), ''));
    final scale = baseScale ?? examFontScale;
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Html(
        data: text,
        style: {
          'body': Style(
            color: MarkazColors.ink,
            fontFamily: rtl ? 'Amiri' : 'Roboto',
            fontSize: FontSize((rtl ? 22 : 16) * scale),
            lineHeight: LineHeight(rtl ? 1.7 : 1.5),
            margin: Margins.zero,
            padding: HtmlPaddings.zero,
          ),
          'p': Style(margin: Margins.only(bottom: 6)),
        },
      ),
    );
  }

  List<Widget> controls(Json q) {
    final a = obj(answers[id(q)]),
        dt = obj(q['dataTambahan'] is String
            ? jsonDecode(q['dataTambahan'])
            : q['dataTambahan']),
        j = obj(a['jawabanData']);
    final type = val(q['tipeSoal']);
    void save(Json v) => edit(q, {
          'jawabanData': {...j, ...v}
        });
    final opts = rows(q[widget.tauzi ? 'jawabanList' : 'opsiList']);

    Widget input(String label, String initial, void Function(String) fn) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ExamTextInput(
            key: ValueKey('${id(q)}:$label'),
            value: initial,
            label: label,
            keyboard: keyboard,
            onChanged: fn,
          ),
        );

    // ── Pilihan Ganda, PG Multi, Benar/Salah, Mufrodat, Isian beropsi ──────
    if (opts.isNotEmpty) {
      final isMulti = type == 'PG_MULTI';
      final selectedMulti = Set.of(j['selectedIds'] as List? ?? []);
      final isTrueFalse = type == 'BENAR_SALAH' && opts.length == 2;
      final isArabicOpts = !widget.tauzi &&
          opts.any((o) =>
              arabicText(val(o['teks']).replaceAll(RegExp(r'<[^>]*>'), '')));
      const latinLetters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
      const arabicLetters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح'];

      Widget buildOptionCard(int optIdx, Json o) {
        final selected = isMulti
            ? selectedMulti.contains(o['id'])
            : a[widget.tauzi ? 'jawabanId' : 'opsiId'] == o['id'];
        final badgeLetter = isArabicOpts
            ? (optIdx < arabicLetters.length
                ? arabicLetters[optIdx]
                : '${optIdx + 1}')
            : (optIdx < latinLetters.length
                ? latinLetters[optIdx]
                : '${optIdx + 1}');
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: selected ? MarkazColors.tint : MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? MarkazColors.ink : MarkazColors.line,
              width: selected ? 1.8 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (isMulti) {
                final ids = Set.of(selectedMulti);
                if (selected) {
                  ids.remove(o['id']);
                } else {
                  ids.add(o['id']);
                }
                save({'selectedIds': ids.toList()});
              } else {
                edit(q, {widget.tauzi ? 'jawabanId' : 'opsiId': o['id']});
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? MarkazColors.gold : MarkazColors.ivory,
                      borderRadius: BorderRadius.circular(isMulti ? 8 : 15),
                      border: Border.all(
                        color: selected ? MarkazColors.ink : MarkazColors.line,
                      ),
                    ),
                    child: isMulti
                        ? Icon(
                            selected ? Icons.check_rounded : Icons.add_rounded,
                            size: 16,
                            color: selected
                                ? MarkazColors.ink
                                : MarkazColors.muted,
                          )
                        : Text(
                            badgeLetter,
                            style: TextStyle(
                              fontFamily: isArabicOpts ? 'Amiri' : 'Roboto',
                              fontSize: isArabicOpts ? 15 : 13,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? MarkazColors.ink
                                  : MarkazColors.muted,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        rich(o['teks']),
                        if (o['gambarUrl'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                widget.api.origin
                                    .resolve(o['gambarUrl'])
                                    .toString(),
                                errorBuilder: (_, __, ___) => const Text(
                                    'Gambar belum termuat.'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsets.only(left: 6, top: 4),
                      child: Icon(Icons.check_circle_rounded,
                          size: 18, color: MarkazColors.ink),
                    ),
                ],
              ),
            ),
          ),
        );
      }

      return [
        if (!widget.tauzi)
          _infoStrip(
            isMulti ? 'MULTI' : 'PILIH',
            isMulti
                ? 'Pilih semua jawaban yang benar (${selectedMulti.length} dipilih).'
                : type == 'BENAR_SALAH'
                    ? 'Tentukan apakah pernyataan di atas benar atau salah.'
                    : 'Pilih satu jawaban yang paling tepat.',
          ),
        if (isTrueFalse)
          LayoutBuilder(
            builder: (context, box) {
              final sideBySide = box.maxWidth >= 340 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.4;
              if (sideBySide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: buildOptionCard(0, opts[0])),
                    const SizedBox(width: 10),
                    Expanded(child: buildOptionCard(1, opts[1])),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  buildOptionCard(0, opts[0]),
                  buildOptionCard(1, opts[1]),
                ],
              );
            },
          )
        else
          for (var optIdx = 0; optIdx < opts.length; optIdx++)
            buildOptionCard(optIdx, opts[optIdx]),
      ];
    }

    // ── MENJODOHKAN (Tap-to-Connect, selaras SIAKAD web) ────────────────────
    if (type == 'MENJODOHKAN') {
      final lefts = List.of(dt['lefts'] ?? []);
      final rights = List.of(dt['rights'] ?? []);
      final pairs = rows(j['pairs']);
      final pairedRights = <dynamic>{
        for (final p in pairs)
          if (p['right'] != null) p['right'],
      };

      void setPair(dynamic leftItem, dynamic rightItem) {
        final next = [
          ...pairs.where((p) => p['left'] != leftItem && p['right'] != rightItem),
          if (rightItem != null) {'left': leftItem, 'right': rightItem},
        ];
        save({'pairs': next});
      }

      return [
        _infoStrip(
          'PASANGKAN',
          'Ketuk item pada Kolom A, lalu ketuk pasangannya di Kolom B. Ketuk ikon silang untuk melepas pasangan.',
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text(
            'Kolom A · Pertanyaan',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: MarkazColors.muted),
          ),
        ),
        for (var i = 0; i < lefts.length; i++)
          Builder(builder: (_) {
            final leftItem = lefts[i];
            final pairedRight =
                pairs.where((p) => p['left'] == leftItem).firstOrNull?['right'];
            final isActive = _activeMatchLeft == i;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isActive
                    ? MarkazColors.tint
                    : pairedRight != null
                        ? MarkazColors.surface
                        : MarkazColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive
                      ? MarkazColors.ink
                      : pairedRight != null
                          ? MarkazColors.gold
                          : MarkazColors.line,
                  width: isActive ? 1.8 : 1.2,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => updateUi(
                    () => _activeMatchLeft = isActive ? null : i),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isActive || pairedRight != null
                                  ? MarkazColors.gold
                                  : MarkazColors.ivory,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: MarkazColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: rich(leftItem)),
                        ],
                      ),
                      if (pairedRight != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: MarkazColors.tint,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: MarkazColors.gold),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.link_rounded,
                                  size: 16, color: MarkazColors.warning),
                              const SizedBox(width: 6),
                              Expanded(child: rich(pairedRight)),
                              InkWell(
                                onTap: () => setPair(leftItem, null),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.close_rounded,
                                      size: 18, color: MarkazColors.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text(
            'Kolom B · Pilihan Pasangan',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: MarkazColors.muted),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final rightItem in rights)
                Builder(builder: (_) {
                  final used = pairedRights.contains(rightItem);
                  return ActionChip(
                    backgroundColor:
                        used ? MarkazColors.ivory : MarkazColors.surface,
                    side: BorderSide(
                      color: used ? MarkazColors.line : MarkazColors.gold,
                    ),
                    label: Text(
                      val(rightItem).replaceAll(RegExp(r'<[^>]*>'), ''),
                      style: TextStyle(
                        color: used ? MarkazColors.muted : MarkazColors.ink,
                        decoration:
                            used ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    onPressed: used
                        ? null
                        : () {
                            int targetIdx = _activeMatchLeft ??
                                lefts.indexWhere((l) => pairs
                                    .where((p) => p['left'] == l)
                                    .isEmpty);
                            if (targetIdx >= 0 && targetIdx < lefts.length) {
                              setPair(lefts[targetIdx], rightItem);
                              final nextEmpty = lefts.indexWhere((l) =>
                                  l != lefts[targetIdx] &&
                                  pairs.where((p) => p['left'] == l).isEmpty);
                              updateUi(() => _activeMatchLeft =
                                  nextEmpty >= 0 ? nextEmpty : null);
                            }
                          },
                  );
                }),
            ],
          ),
        ),
      ];
    }

    // ── DRAG_KATEGORI (Klasifikasi tombol per item, selaras SIAKAD web) ─────
    if (type == 'DRAG_KATEGORI') {
      final categories = List.of(dt['categories'] ?? []);
      final items = rows(dt['items']);
      final entries = rows(j['items']);

      return [
        _infoStrip(
          'KATEGORI',
          'Pilih kategori yang tepat untuk masing-masing item di bawah ini.',
        ),
        for (final item in items)
          Builder(builder: (_) {
            final itemText = item['text'];
            final selectedCat = entries
                .where((e) => e['text'] == itemText)
                .firstOrNull?['category'];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selectedCat != null
                    ? MarkazColors.tint.withValues(alpha: .55)
                    : MarkazColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selectedCat != null
                      ? MarkazColors.gold
                      : MarkazColors.line,
                  width: selectedCat != null ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rich(itemText),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in categories)
                        ChoiceChip(
                          label: Text(val(cat), softWrap: true),
                          selected: selectedCat == cat,
                          selectedColor: MarkazColors.gold,
                          onSelected: (_) {
                            final nextVal = selectedCat == cat ? null : cat;
                            save({
                              'items': [
                                ...entries.where((e) => e['text'] != itemText),
                                if (nextVal != null)
                                  {'text': itemText, 'category': nextVal},
                              ]
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ];
    }

    // ── SUSUN_HURUF ─────────────────────────────────────────────────────────
    if (type == 'SUSUN_HURUF') {
      final original = List.of(dt['hurufAcak'] ?? []);
      final selected = List<int>.from(j['susunanIndices'] ?? [])
          .where((i) => i >= 0 && i < original.length)
          .toList();
      return [
        _infoStrip(
          'SUSUN',
          'Ketuk huruf di bawah untuk menyusun kata. Ketuk huruf di kotak hasil untuk melepasnya.',
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.gold, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Hasil Susunan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MarkazColors.warning,
                      ),
                    ),
                  ),
                  if (selected.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => save({'susunanIndices': []}),
                      child: const Text('Susun ulang',
                          style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (selected.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Ketuk huruf dari kotak di bawah…',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MarkazColors.muted, fontSize: 13),
                  ),
                )
              else
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < selected.length; i++)
                        InputChip(
                          backgroundColor: MarkazColors.tint,
                          side: const BorderSide(color: MarkazColors.gold),
                          label: Text(
                            val(original[selected[i]]),
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 24 * examFontScale,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onDeleted: () {
                            final next = [...selected]..removeAt(i);
                            save({'susunanIndices': next});
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Bank Huruf',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MarkazColors.muted,
                ),
              ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (var i = 0; i < original.length; i++)
                      ActionChip(
                        backgroundColor: selected.contains(i)
                            ? MarkazColors.ivory
                            : MarkazColors.surface,
                        side: BorderSide(
                          color: selected.contains(i)
                              ? MarkazColors.line
                              : MarkazColors.outline,
                        ),
                        label: Text(
                          val(original[i]),
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 24 * examFontScale,
                            color: selected.contains(i)
                                ? MarkazColors.line
                                : MarkazColors.ink,
                          ),
                        ),
                        onPressed: selected.contains(i)
                            ? null
                            : () => save({
                                  'susunanIndices': [...selected, i]
                                }),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ];
    }

    // ── MENGURUTKAN ─────────────────────────────────────────────────────────
    if (type == 'MENGURUTKAN') {
      final original = List.of(dt['items'] ?? []);
      final order = List.of(j['items'] ?? original);
      return [
        _infoStrip(
          'URUTKAN',
          'Geser ikon garis tiga atau gunakan tombol panah naik/turun untuk menyusun urutan yang benar.',
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: order.length,
          onReorder: (from, to) {
            if (to > from) to--;
            final next = [...order];
            next.insert(to, next.removeAt(from));
            save({'items': next});
          },
          itemBuilder: (context, i) => Container(
            key: ValueKey('${id(q)}:order:$i'),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: MarkazColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MarkazColors.line),
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: MarkazColors.gold,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: MarkazColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: rich(order[i])),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Naik',
                      onPressed: i == 0
                          ? null
                          : () {
                              final next = [...order];
                              next.insert(i - 1, next.removeAt(i));
                              save({'items': next});
                            },
                      icon: const Icon(Icons.keyboard_arrow_up_rounded,
                          size: 20),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Turun',
                      onPressed: i >= order.length - 1
                          ? null
                          : () {
                              final next = [...order];
                              next.insert(i + 1, next.removeAt(i));
                              save({'items': next});
                            },
                      icon: const Icon(Icons.keyboard_arrow_down_rounded,
                          size: 20),
                    ),
                  ],
                ),
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.drag_handle_rounded,
                        color: MarkazColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => save({'items': order}),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Konfirmasi urutan'),
          ),
        ),
      ];
    }

    // ── DRAG_TO_BLANK & PARAGRAF_RUMPANG ────────────────────────────────────
    if (type == 'DRAG_TO_BLANK' || type == 'PARAGRAF_RUMPANG') {
      final values = obj(j['answers']);
      final paragraph = val(dt['paragraf']).replaceAll(RegExp(r'<[^>]*>'), '');
      final tokens = RegExp(r'\{\{(\d+)\}\}').allMatches(paragraph).toList();
      final indices = tokens.isNotEmpty
          ? tokens.map((m) => m[1]!).toList()
          : rows(dt['blanks']).map((b) => '${b['index']}').toList();
      final bank = List<String>.from(dt['wordBank'] ?? []);
      bool available(String word) =>
          values.values.where((v) => v == word).length <
          bank.where((w) => w == word).length;

      Widget hole(String idxStr) {
        if (type == 'PARAGRAF_RUMPANG') {
          return SizedBox(
            width: 150,
            child: input(
              'Isian $idxStr',
              values[idxStr]?.toString() ?? '',
              (v) => save({
                'answers': {...values, idxStr: v}
              }),
            ),
          );
        }
        final filled = values[idxStr]?.toString().trim().isNotEmpty == true;
        return DragTarget<String>(
          onWillAcceptWithDetails: (d) => available(d.data),
          onAcceptWithDetails: (d) => save({
            'answers': {...values, idxStr: d.data}
          }),
          builder: (context, candidate, rejected) => InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: filled
                ? () {
                    final next = {...values}..remove(idxStr);
                    save({'answers': next});
                  }
                : null,
            child: Container(
              constraints: const BoxConstraints(minWidth: 68),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: candidate.isNotEmpty
                    ? MarkazColors.gold
                    : filled
                        ? MarkazColors.tint
                        : MarkazColors.ivory,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: filled ? MarkazColors.gold : MarkazColors.outline,
                  width: filled ? 1.8 : 1,
                ),
              ),
              child: Text(
                filled ? values[idxStr].toString() : '... $idxStr',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: arabicText(paragraph) ? 'Amiri' : 'Roboto',
                  fontSize: (arabicText(paragraph) ? 20 : 14) * examFontScale,
                  fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
                  color: filled ? MarkazColors.ink : MarkazColors.muted,
                ),
              ),
            ),
          ),
        );
      }

      final spans = <InlineSpan>[];
      var cursor = 0;
      for (final token in tokens) {
        spans.add(TextSpan(text: paragraph.substring(cursor, token.start)));
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: hole(token[1]!),
          ),
        ));
        cursor = token.end;
      }
      spans.add(TextSpan(text: paragraph.substring(cursor)));
      final isRtlPara = arabicText(paragraph);

      return [
        _infoStrip(
          type == 'DRAG_TO_BLANK' ? 'LENGKAPI' : 'ISIAN',
          type == 'DRAG_TO_BLANK'
              ? 'Ketuk kata pada Bank Kata di bawah untuk mengisi kotak kosong, atau ketuk kotak terisi untuk mengosongkannya.'
              : 'Lengkapi setiap bagian kosong pada paragraf di bawah ini.',
        ),
        if (paragraph.isNotEmpty && paragraph != '—')
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MarkazColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MarkazColors.line),
            ),
            child: Text.rich(
              TextSpan(children: spans),
              textDirection: isRtlPara ? TextDirection.rtl : TextDirection.ltr,
              style: TextStyle(
                fontFamily: isRtlPara ? 'Amiri' : 'Roboto',
                fontSize: (isRtlPara ? 22 : 16) * examFontScale,
                height: 2.0,
                color: MarkazColors.ink,
              ),
            ),
          ),
        if (tokens.isEmpty) ...[
          const SizedBox(height: 8),
          for (final idxStr in indices) hole(idxStr),
        ],
        if (type == 'DRAG_TO_BLANK') ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MarkazColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MarkazColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Bank Kata',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: MarkazColors.muted,
                  ),
                ),
                const SizedBox(height: 10),
                Directionality(
                  textDirection:
                      isRtlPara ? TextDirection.rtl : TextDirection.ltr,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final word in bank)
                        Draggable<String>(
                          data: word,
                          maxSimultaneousDrags: available(word) ? 1 : 0,
                          feedback: Material(
                            elevation: 4,
                            borderRadius: BorderRadius.circular(10),
                            color: MarkazColors.gold,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              child: Text(
                                word,
                                style: TextStyle(
                                  fontFamily:
                                      arabicText(word) ? 'Amiri' : 'Roboto',
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: MarkazColors.ink,
                                ),
                              ),
                            ),
                          ),
                          child: ActionChip(
                            backgroundColor: available(word)
                                ? MarkazColors.surface
                                : MarkazColors.ivory,
                            side: BorderSide(
                              color: available(word)
                                  ? MarkazColors.gold
                                  : MarkazColors.line,
                            ),
                            label: Text(
                              word,
                              style: TextStyle(
                                fontFamily:
                                    arabicText(word) ? 'Amiri' : 'Roboto',
                                fontSize:
                                    (arabicText(word) ? 19 : 14) * examFontScale,
                                color: available(word)
                                    ? MarkazColors.ink
                                    : MarkazColors.line,
                              ),
                            ),
                            onPressed: !available(word)
                                ? null
                                : () {
                                    final blank = indices
                                        .where((i) =>
                                            values[i] == null ||
                                            values[i] == '')
                                        .firstOrNull;
                                    if (blank != null) {
                                      save({
                                        'answers': {...values, blank: word}
                                      });
                                    }
                                  },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ];
    }

    // ── TABEL_TASRIF ────────────────────────────────────────────────────────
    if (type == 'TABEL_TASRIF') {
      final cells = obj(j['cells']);
      final headers = List.of(dt['headers'] ?? []);
      final colWidth = (140.0 * _tableZoom).clamp(110.0, 200.0);
      final labelColWidth = (82.0 * _tableZoom).clamp(68.0, 110.0);
      return [
        _infoStrip(
          'TASRIF',
          'Isi sel tabel yang kosong. Geser tabel ke kiri/kanan untuk melihat seluruh kolom.',
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: MarkazColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: MarkazColors.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Perkecil tabel',
                    onPressed: _tableZoom <= 0.8
                        ? null
                        : () => updateUi(() => _tableZoom =
                            (_tableZoom - 0.1).clamp(0.8, 1.3)),
                    icon: const Icon(Icons.remove, size: 16),
                  ),
                  Text(
                    '${(_tableZoom * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: MarkazColors.muted,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Perbesar tabel',
                    onPressed: _tableZoom >= 1.3
                        ? null
                        : () => updateUi(() => _tableZoom =
                            (_tableZoom + 0.1).clamp(0.8, 1.3)),
                    icon: const Icon(Icons.add, size: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Table(
                defaultColumnWidth: FixedColumnWidth(colWidth),
                columnWidths: {0: FixedColumnWidth(labelColWidth)},
                border: TableBorder.all(color: MarkazColors.line),
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: MarkazColors.tint),
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'الصيغة',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: MarkazColors.ink,
                          ),
                        ),
                      ),
                      for (final h in headers)
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            val(h),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: MarkazColors.ink,
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final (i, r) in rows(dt['rows']).indexed)
                    TableRow(
                      decoration: BoxDecoration(
                        color: i.isEven
                            ? MarkazColors.surface
                            : MarkazColors.ivory.withValues(alpha: .7),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: rich(r['label']),
                        ),
                        for (var k = 0; k < headers.length; k++)
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: Builder(builder: (_) {
                              final c =
                                  rows(r['cells']).elementAtOrNull(k) ?? {};
                              return c['isBlank'] == true
                                  ? input(
                                      '${val(r['label'])} · ${headers[k]}',
                                      val(cells['$i-$k']) == '—'
                                          ? ''
                                          : val(cells['$i-$k']),
                                      (v) => save({
                                        'cells': {...cells, '$i-$k': v}
                                      }),
                                    )
                                  : Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8, horizontal: 4),
                                        child: rich(
                                            val(c['value']).split('|').first),
                                      ),
                                    );
                            }),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    // ── IDENTIFIKASI_KESALAHAN (Aliran kalimat utuh, selaras SIAKAD web) ────
    if (type == 'IDENTIFIKASI_KESALAHAN') {
      final words = (dt['words'] as List?) ??
          rows(dt['segments']).map((s) => s['text']).toList();
      final multi = dt['words'] == null;
      final indices = List<int>.from(j['selectedIndices'] ?? []);
      final isRtl = words.any((w) => arabicText(val(w)));

      return [
        _infoStrip(
          'KOREKSI',
          'Ketuk kata atau bagian kalimat yang mengandung kesalahan tata bahasa.',
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Directionality(
            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: Wrap(
              spacing: 8,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final (i, w) in words.indexed)
                  Builder(builder: (_) {
                    final selected =
                        multi ? indices.contains(i) : j['selectedIndex'] == i;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (multi) {
                          final next = [...indices];
                          if (selected) {
                            next.remove(i);
                          } else {
                            next.add(i);
                          }
                          save({'selectedIndices': next});
                        } else {
                          save({'selectedIndex': selected ? null : i});
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? MarkazColors.danger.withValues(alpha: .14)
                              : MarkazColors.ivory,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? MarkazColors.danger
                                : MarkazColors.line,
                            width: selected ? 1.8 : 1,
                          ),
                        ),
                        child: Text(
                          val(w),
                          style: TextStyle(
                            fontFamily: isRtl ? 'Amiri' : 'Roboto',
                            fontSize: (isRtl ? 22 : 16) * examFontScale,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? MarkazColors.danger
                                : MarkazColors.ink,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ];
    }

    // ── STABILO_SYNTAX (Wacana + Palet Warna Stabilo, selaras SIAKAD web) ───
    if (type == 'STABILO_SYNTAX') {
      final assigns = obj(j['assignments']);
      final rawWords = List.of(dt['words'] ?? []);
      final rawCats = List.of(dt['categories'] ?? []);
      final cats = <({String name, String label, Color color})>[
        for (var ci = 0; ci < rawCats.length; ci++)
          () {
            final c = rawCats[ci];
            final fallback = _relasiPalette[ci % _relasiPalette.length];
            if (c is Map) {
              final n = val(c['name']);
              final lbl = c['label']?.toString().trim();
              return (
                name: n,
                label: lbl != null && lbl.isNotEmpty ? lbl : n,
                color: _parseColor(c['color'], fallback),
              );
            }
            final n = val(c);
            return (name: n, label: n, color: fallback);
          }(),
      ];
      final effectiveActive =
          _activeStabiloCategory ?? (cats.isNotEmpty ? cats.first.name : null);
      final isRtl = rawWords
          .any((w) => arabicText(val(w is Map ? w['text'] : w)));

      return [
        _infoStrip(
          'STABILO',
          'Pilih kategori warna di bawah, lalu ketuk kata pada wacana untuk menandai atau menghapus tanda.',
        ),
        // Wacana
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Directionality(
            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: Wrap(
              spacing: 8,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final (i, w) in rawWords.indexed)
                  Builder(builder: (_) {
                    final wordText = val(w is Map ? w['text'] : w);
                    final assignedName = assigns['$i']?.toString();
                    final matchedCat = cats
                        .where((c) => c.name == assignedName)
                        .firstOrNull;
                    final colorized = matchedCat != null;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: effectiveActive == null
                          ? null
                          : () {
                              final next = {...assigns};
                              if (assignedName == effectiveActive) {
                                next.remove('$i');
                              } else {
                                next['$i'] = effectiveActive;
                              }
                              save({'assignments': next});
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: colorized
                              ? matchedCat.color
                              : MarkazColors.ivory,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colorized
                                ? matchedCat.color
                                : MarkazColors.line,
                          ),
                        ),
                        child: Text(
                          wordText,
                          style: TextStyle(
                            fontFamily: isRtl ? 'Amiri' : 'Roboto',
                            fontSize: (isRtl ? 22 : 16) * examFontScale,
                            fontWeight:
                                colorized ? FontWeight.w700 : FontWeight.w500,
                            color: colorized ? Colors.white : MarkazColors.ink,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Palet Warna Kategori
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: MarkazColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MarkazColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Palet Kategori Stabilo',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MarkazColors.muted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in cats)
                    Builder(builder: (_) {
                      final active = effectiveActive == cat.name;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => updateUi(
                            () => _activeStabiloCategory = cat.name),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: cat.color,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active
                                  ? MarkazColors.ink
                                  : Colors.transparent,
                              width: 2.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (active)
                                const Padding(
                                  padding: EdgeInsets.only(right: 5),
                                  child: Icon(Icons.check_rounded,
                                      size: 15, color: Colors.white),
                                ),
                              Text(
                                cat.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ],
          ),
        ),
      ];
    }

    // ── JARING_RELASI (Pilih node kiri + tautkan chip kanan) ────────────────
    if (type == 'JARING_RELASI') {
      final conn = rows(j['connections']);
      final leftItems = List.of(dt['leftItems'] ?? []);
      final rightItems = List.of(dt['rightItems'] ?? []);
      final activeIdx =
          _activeRelasiLeft ?? (leftItems.isNotEmpty ? 0 : null);

      List<int> linkedFor(int leftIdx) {
        final raw =
            conn.where((c) => c['left'] == leftIdx).firstOrNull?['right'];
        return raw is List ? raw.whereType<num>().map((e) => e.toInt()).toList() : [];
      }

      void toggleLink(int leftIdx, int rightIdx) {
        final sel = linkedFor(leftIdx);
        if (sel.contains(rightIdx)) {
          sel.remove(rightIdx);
        } else {
          sel.add(rightIdx);
        }
        save({
          'connections': [
            ...conn.where((c) => c['left'] != leftIdx),
            if (sel.isNotEmpty) {'left': leftIdx, 'right': sel},
          ]
        });
      }

      return [
        _infoStrip(
          'RELASI',
          'Pilih item di daftar kiri, lalu ketuk satu atau lebih pilihan di bawah untuk menghubungkannya.',
        ),
        for (var i = 0; i < leftItems.length; i++)
          Builder(builder: (_) {
            final isActive = activeIdx == i;
            final linked = linkedFor(i);
            final accent = _relasiPalette[i % _relasiPalette.length];
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isActive ? MarkazColors.tint : MarkazColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive ? MarkazColors.ink : MarkazColors.line,
                  width: isActive ? 1.8 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => updateUi(() => _activeRelasiLeft = i),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: accent, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: rich(leftItems[i])),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: linked.isNotEmpty
                                  ? accent.withValues(alpha: .15)
                                  : MarkazColors.ivory,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${linked.length} relasi',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: linked.isNotEmpty
                                    ? accent
                                    : MarkazColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (linked.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final rIdx in linked)
                              if (rIdx >= 0 && rIdx < rightItems.length)
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor:
                                      accent.withValues(alpha: .12),
                                  side: BorderSide(
                                      color: accent.withValues(alpha: .5)),
                                  label: Text(
                                    val(rightItems[rIdx]),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: accent,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        if (activeIdx != null && activeIdx < leftItems.length) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MarkazColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MarkazColors.gold),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Hubungkan "${val(leftItems[activeIdx])}" dengan:',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: MarkazColors.warning,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var k = 0; k < rightItems.length; k++)
                      FilterChip(
                        label: Text(val(rightItems[k]), softWrap: true),
                        selected: linkedFor(activeIdx).contains(k),
                        selectedColor: MarkazColors.gold,
                        onSelected: (_) => toggleLink(activeIdx, k),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ];
    }

    // ── Tipe tidak didukung ─────────────────────────────────────────────────
    if (!widget.tauzi &&
        !{
          'ESSAY',
          'ESSAY_SINGKAT',
          'ESSAY_ARAB',
          'ESSAY_PANJANG',
          'ESSAY_GAMBAR',
          'ISIAN_SAMPING',
          'ISIAN_BAWAH',
          'KITABAH'
        }.contains(type)) {
      return [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MarkazColors.danger.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: MarkazColors.danger.withValues(alpha: .3)),
          ),
          child: Text(
            'Jenis soal $type belum didukung. Hubungi pengawas; jangan kirim jawaban pengganti.',
            style: const TextStyle(color: MarkazColors.danger),
          ),
        ),
      ];
    }

    // ── ESSAY / KITABAH / ISIAN teks ────────────────────────────────────────
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MarkazColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: MarkazColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (dt['huruf'] is List) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: MarkazColors.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: rich((dt['huruf'] as List).join(' · ')),
              ),
            ],
            input(
              'Jawaban Anda',
              a['jawabanTeks'] ?? '',
              (v) => edit(q, {'jawabanTeks': v}),
            ),
          ],
        ),
      ),
    ];
  }
}
