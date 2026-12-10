import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/markaz_theme.dart';

// Tata letak huruf mengikuti SIAKAD src/lib/exam-keyboard.ts & Gboard.
const arabicRows = [
  ['ض', 'ص', 'ث', 'ق', 'ف', 'غ', 'ع', 'ه', 'خ', 'ح', 'ج'],
  ['ش', 'س', 'ي', 'ب', 'ل', 'ا', 'ت', 'ن', 'م', 'ك', 'ط'],
  ['ذ', 'ء', 'ؤ', 'ر', 'ى', 'ة', 'و', 'ز', 'ظ', 'د'],
];

const pegonRows = [
  ['ض', 'ص', 'ث', 'ق', 'ف', 'غ', 'ع', 'ه', 'خ', 'ح'],
  ['ش', 'س', 'ي', 'ب', 'ل', 'ا', 'ت', 'ن', 'م', 'ج'],
  ['ڠ', 'ز', 'ۑ', 'ر', 'ڤ', 'چ', 'ة', 'و', 'ڮ', 'ك'],
  ['ڽ', 'د', 'ذ', 'ࢮ', 'ࢌ', 'ط', 'ظ', 'ۋ'],
];

class PegonSpecialKey {
  const PegonSpecialKey({
    required this.value,
    this.display,
    this.subLabel,
    this.label,
    this.span = 1,
    this.isPhrase = false,
  });

  final String value;
  final String? display;
  final String? subLabel;
  final String? label;
  final int span;
  final bool isPhrase;
}

const List<List<PegonSpecialKey>> pegonHarokatRows = [
  [
    PegonSpecialKey(value: 'َ', subLabel: '-a', label: 'Fathah (-a)'),
    PegonSpecialKey(value: 'ً', subLabel: '-an', label: 'Fathatain (-an)'),
    PegonSpecialKey(value: 'ُ', subLabel: '-u', label: 'Dammah (-u)'),
    PegonSpecialKey(value: 'ٌ', subLabel: '-un', label: 'Dammatain (-un)'),
    PegonSpecialKey(value: 'ى', label: 'Alif Maqsurah'),
    PegonSpecialKey(value: 'ئ', label: 'Ya Hamzah'),
    PegonSpecialKey(value: 'ؤ', label: 'Waw Hamzah'),
    PegonSpecialKey(value: 'إ', label: 'Alif Hamzah Bawah'),
    PegonSpecialKey(value: 'أ', label: 'Alif Hamzah Atas'),
    PegonSpecialKey(value: 'ء', label: 'Hamzah'),
  ],
  [
    PegonSpecialKey(value: 'ِ', subLabel: '-i', label: 'Kasrah (-i)'),
    PegonSpecialKey(value: 'ٍ', subLabel: '-in', label: 'Kasratain (-in)'),
    PegonSpecialKey(value: 'ٓ', subLabel: '-ě', label: 'Pepet Pegon (-ě)'),
    PegonSpecialKey(value: 'ْ', subLabel: 'sukun', label: 'Sukun'),
    PegonSpecialKey(value: '۝', label: 'Tanda Ayat'),
    PegonSpecialKey(value: '۞', label: 'Ornamen Rub El Hizb'),
    PegonSpecialKey(value: '۩', label: 'Tanda Sajdah'),
    PegonSpecialKey(value: '﴾', label: 'Kurung Ornamen Kiri'),
    PegonSpecialKey(value: '﴿', label: 'Kurung Ornamen Kanan'),
    PegonSpecialKey(value: 'ـ', label: 'Tatweel (Pemanjang)'),
  ],
  [
    PegonSpecialKey(
        value: 'ٰ', subLabel: '-ā', label: 'Alif Kecil / Fathah Panjang (-ā)'),
    PegonSpecialKey(value: 'ٖ', subLabel: '-ī', label: 'Kasrah Panjang (-ī)'),
    PegonSpecialKey(value: 'ٗ', subLabel: '-ū', label: 'Dammah Panjang (-ū)'),
    PegonSpecialKey(value: 'ّ', subLabel: 'sadah', label: 'Syaddah / Tasydid'),
    PegonSpecialKey(
        value: 'ﷺ', label: 'Shallallahu Alaihi Wasallam', isPhrase: true),
    PegonSpecialKey(value: 'ﷻ', label: 'Jalla Jalaluhu', isPhrase: true),
    PegonSpecialKey(
        value: 'مُحَمَّد', display: 'مُحَمَّد', label: 'Muhammad', isPhrase: true),
    PegonSpecialKey(
        value: 'الله', display: 'الله', label: 'Allah', isPhrase: true),
    PegonSpecialKey(
      value: 'بِسْمِ اللهِ الرَّحْمٰنِ الرَّحِيْمِ',
      display: '﷽',
      label: 'Bismillahirrahmanirrahim',
      span: 2,
      isPhrase: true,
    ),
  ],
  [
    PegonSpecialKey(
        value: 'قُدِّسَ سِرُّهُ',
        display: 'قدس سره',
        label: 'Qaddasallahu Sirrahu',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَحِمَهُمُ اللهُ',
        display: 'رحمهم الله',
        label: 'Rahimahumullah',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَحِمَهُ اللهُ',
        display: 'رحمه الله',
        label: 'Rahimahullah',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَضِيَ اللهُ عَنْهُمْ',
        display: 'رضي الله عنهم',
        label: 'Radhiyallahu Anhum',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَضِيَ اللهُ عَنْهُمَا',
        display: 'رضي الله عنهما',
        label: 'Radhiyallahu Anhuma',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَضِيَ اللهُ عَنْهَا',
        display: 'رضي الله عنها',
        label: 'Radhiyallahu Anha',
        isPhrase: true),
    PegonSpecialKey(
        value: 'رَضِيَ اللهُ عَنْهُ',
        display: 'رضي الله عنه',
        label: 'Radhiyallahu Anhu',
        isPhrase: true),
    PegonSpecialKey(
        value: 'عَلَيْهِ السَّلَامُ',
        display: 'عليه السلام',
        label: 'Alaihissalam',
        isPhrase: true),
  ],
];

const latinRows = [
  ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
  ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'],
  ['z', 'x', 'c', 'v', 'b', 'n', 'm'],
];

const List<List<List<String>>> arabicSymbolPages = [
  [
    ['١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩', '٠'],
    ['؛', ':', '!', '؟', '-', '_', '+', '(', ')', '/'],
    ['"', "'", '«', '»', '،', '.', '*'],
  ],
  [
    ['٪', '٫', '٬', '~', '^', '=', '{', '}', '[', ']'],
    ['<', '>', '\\', '|', '#', '@', '&', r'$', '×', '÷'],
    ['﴿', '﴾', '…', '—', '–', '•', '°'],
  ],
];

const List<List<List<String>>> latinSymbolPages = [
  [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['@', '#', r'$', '_', '&', '-', '+', '(', ')', '/'],
    ['*', '"', "'", ':', ';', '!', '?'],
  ],
  [
    ['~', '`', '|', '%', '^', '=', '{', '}', '[', ']'],
    ['<', '>', '\\', '°', '×', '÷', '±', '≠', '≤', '≥'],
    ['«', '»', '…', '—', '–', '•', '§'],
  ],
];

const harakat = ['َ', 'ُ', 'ِ', 'ّ', 'ْ'];

const keyVariants = {
  'ا': ['ا', 'أ', 'إ', 'آ', 'ٱ'],
  'و': ['و', 'ؤ', 'ۋ', 'ۏ'],
  'ي': ['ي', 'ى', 'ئ', 'ۑ'],
  'ء': ['ء', 'أ', 'إ', 'ؤ', 'ئ'],
  'ه': ['ه', 'ة'],
  'ة': ['ة', 'ه', 'ت'],
  'ل': ['ل', 'لا', 'لأ', 'لإ', 'لآ'],
  'لا': ['لا', 'لأ', 'لإ', 'لآ'],
  'ڮ': ['ڮ', 'ݢ', 'گ', 'ڭ'],
  'ۑ': ['ۑ', 'ڽ', 'ي'],
  'ڽ': ['ڽ', 'ۑ', 'ن'],
  'ࢮ': ['ࢮ', 'ڎ', 'ڏ', 'ڊ'],
  'ࢌ': ['ࢌ', 'ڟ', 'ط'],
  'ڤ': ['ڤ', 'پ', 'ف'],
  'ۋ': ['ۋ', 'ۏ', 'ؤ', 'و'],
  'َ': ['َ', 'ً', 'ٰ'],
  'ُ': ['ُ', 'ٌ', 'ٗ'],
  'ِ': ['ِ', 'ٍ', 'ٖ'],
  'ّ': ['ّ', 'َّ', 'ُّ', 'ِّ', 'ًّ', 'ٌّ', 'ٍّ'],
  'ْ': ['ْ', 'ّ', 'ٓ'],
  '.': ['.', ',', '،', '؛', ':', '؟', '?', '!', '…'],
  ',': [',', '،', ';', ':', '-', '/'],
  '،': ['،', ',', '؛', ':', '-', '/'],
  '؟': ['؟', '?', '!', '.', '،', '؛', '…'],
};

String keyDisplay(String key) =>
    RegExp(r'^[\u064B-\u065F\u0670\u0653\u0656\u0657]').hasMatch(key)
        ? 'ـ$key'
        : key;

bool arabicText(String text) {
  final first = RegExp(r'[A-Za-z\u0621-\u064A\u0671-\u06D3\u08AE\u08AC]')
      .firstMatch(text);
  return first == null ||
      RegExp(r'[\u0621-\u064A\u0671-\u06D3\u08AE\u08AC]').hasMatch(first[0]!);
}

TextEditingValue insertExamText(TextEditingValue value, String inserted) {
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  final start = selection.start.clamp(0, value.text.length);
  final end = selection.end.clamp(start, value.text.length);
  return TextEditingValue(
      text: value.text.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(offset: start + inserted.length));
}

TextEditingValue deleteExamText(TextEditingValue value) {
  final s = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  if (!s.isCollapsed) return insertExamText(value, '');
  if (s.start == 0) return value;
  // Hapus combining mark dulu sebelum huruf dasar (sama seperti SIAKAD).
  final width = value.text.substring(0, s.start).runes.last > 0xffff ? 2 : 1;
  return insertExamText(
      value.copyWith(
          selection: TextSelection(
              baseOffset: s.start - width, extentOffset: s.start)),
      '');
}

class ExamKeyboardController extends ChangeNotifier {
  TextEditingController? target;
  ValueChanged<String>? changed;
  bool multiline = true;

  void activate(
      TextEditingController controller, ValueChanged<String> onChanged,
      {bool multiple = true}) {
    target = controller;
    changed = onChanged;
    multiline = multiple;
    notifyListeners();
  }

  void close() {
    target = null;
    changed = null;
    notifyListeners();
  }

  void insert(String text) {
    if (target == null) return;
    target!.value = insertExamText(
        target!.value, multiline ? text : text.replaceAll('\n', ''));
    changed?.call(target!.text);
  }

  void delete() {
    if (target == null) return;
    target!.value = deleteExamText(target!.value);
    changed?.call(target!.text);
  }

  void move(bool forward) {
    final t = target;
    if (t == null) return;
    final s = t.selection.isValid
        ? t.selection
        : TextSelection.collapsed(offset: t.text.length);
    var pos = forward ? s.end : s.start;
    if (s.isCollapsed) {
      if (forward && pos < t.text.length) {
        pos += t.text.substring(pos).runes.first > 0xffff ? 2 : 1;
      }
      if (!forward && pos > 0) {
        pos -= t.text.substring(0, pos).runes.last > 0xffff ? 2 : 1;
      }
    }
    t.selection = TextSelection.collapsed(offset: pos);
  }

  /// Gerak visual kiri/kanan sesuai arah teks saat ini (sama seperti SIAKAD).
  void moveVisualLeft() {
    final t = target;
    if (t == null) return;
    move(arabicText(t.text));
  }

  void moveVisualRight() {
    final t = target;
    if (t == null) return;
    move(!arabicText(t.text));
  }
}

class ExamTextInput extends StatefulWidget {
  const ExamTextInput(
      {super.key,
      required this.value,
      required this.label,
      required this.keyboard,
      required this.onChanged,
      this.multiline = true});
  final String value, label;
  final bool multiline;
  final ExamKeyboardController keyboard;
  final ValueChanged<String> onChanged;
  @override
  State<ExamTextInput> createState() => _ExamInput();
}

class _ExamInput extends State<ExamTextInput> {
  late final TextEditingController controller =
      TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(ExamTextInput old) {
    super.didUpdateWidget(old);
    if (controller.text != widget.value) {
      controller.value = TextEditingValue(
          text: widget.value,
          selection: TextSelection.collapsed(offset: widget.value.length));
    }
    if (widget.keyboard.target == controller) {
      widget.keyboard.changed = widget.onChanged;
    }
  }

  @override
  void dispose() {
    if (widget.keyboard.target == controller) {
      widget.keyboard.target = null;
      widget.keyboard.changed = null;
    }
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => TextField(
                controller: controller,
                readOnly: true,
                showCursor: true,
                keyboardType: TextInputType.none,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                contextMenuBuilder: (_, __) => const SizedBox.shrink(),
                textDirection: arabicText(value.text)
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                style: const TextStyle(
                    fontFamily: 'Amiri', fontSize: 21, height: 1.5),
                minLines: 1,
                maxLines: widget.multiline ? 5 : 1,
                decoration: InputDecoration(labelText: widget.label),
                onTap: () {
                  final wasActive = widget.keyboard.target == controller;
                  widget.keyboard.activate(controller, widget.onChanged,
                      multiple: widget.multiline);
                  if (!wasActive) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        Scrollable.ensureVisible(context, alignment: .2);
                      }
                    });
                  }
                },
              ));
}

class ExamKeyboard extends StatefulWidget {
  const ExamKeyboard({super.key, required this.controller});
  final ExamKeyboardController controller;
  @override
  State<ExamKeyboard> createState() => _Keyboard();
}

class _Keyboard extends State<ExamKeyboard> {
  static const Color _kbBg = Color(0xFFE9EEF5);
  static const Color _kbActionBg = Color(0xFFD8E1EE);
  static const Color _kbHarakatBg = Color(0xFFDBE6F4);
  static const Color _kbShadow = Color(0x3D0F172A);
  static const Color _kbActiveBlue = Color(0xFF2563EB);

  bool get landscape =>
      MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
  String language = 'ar'; // 'ar' | 'pegon' | 'id'
  bool numbers = false;
  int symbolPage = 0; // 0 | 1
  bool shift = false;
  bool pegonHarokat = false;
  String? variant;
  String? pressedPreview;
  Timer? hold;

  @override
  void dispose() {
    hold?.cancel();
    super.dispose();
  }

  void _selectLanguage(String next) {
    hold?.cancel();
    setState(() {
      language = next;
      numbers = false;
      symbolPage = 0;
      pegonHarokat = false;
      shift = false;
      variant = null;
      pressedPreview = null;
    });
  }

  void _toggleLanguage() {
    final next = language == 'ar'
        ? 'pegon'
        : language == 'pegon'
            ? 'id'
            : 'ar';
    _selectLanguage(next);
  }

  bool get _isArabicScript => language == 'ar' || language == 'pegon';

  double get _keyHeight => landscape ? 28.0 : (language == 'pegon' ? 37.0 : 41.0);

  Widget _charKey({
    required String value,
    String? displayText,
    String? subLabel,
    String? ariaLabel,
    bool shifted = false,
    bool isPhrase = false,
    int flex = 10,
    Color bgColor = Colors.white,
    double? customHeight,
  }) {
    final output = shifted ? value.toUpperCase() : value;
    final shown = displayText ?? keyDisplay(output);
    final hasVariants = subLabel == null && keyVariants.containsKey(value);
    final h = customHeight ?? _keyHeight;

    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 2.5),
        child: Semantics(
          button: true,
          label: ariaLabel ?? value,
          child: Listener(
            onPointerDown: (_) {
              hold?.cancel();
              if (mounted) {
                setState(() => pressedPreview = shown);
              }
              if (hasVariants) {
                hold = Timer(const Duration(milliseconds: 450), () {
                  if (mounted) {
                    setState(() {
                      variant = value;
                      pressedPreview = null;
                    });
                  }
                });
              }
            },
            onPointerCancel: (_) {
              hold?.cancel();
              if (mounted && pressedPreview != null) {
                setState(() => pressedPreview = null);
              }
            },
            onPointerUp: (_) {
              hold?.cancel();
              if (mounted && pressedPreview != null) {
                setState(() => pressedPreview = null);
              }
            },
            child: Material(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              elevation: 0,
              child: Container(
                height: h,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [
                    BoxShadow(color: _kbShadow, offset: Offset(0, 1)),
                  ],
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    if (variant == null) {
                      widget.controller.insert(output);
                      if (language == 'id' && shift && !numbers) {
                        setState(() => shift = false);
                      }
                    }
                  },
                  child: Stack(
                    children: [
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: subLabel != null
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      shown,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontFamily: 'Amiri',
                                        fontWeight: FontWeight.w700,
                                        fontSize: landscape ? 15 : 17,
                                        height: 1.0,
                                        color: MarkazColors.ink,
                                      ),
                                    ),
                                    Text(
                                      subLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                      style: const TextStyle(
                                        fontFamily: 'Roboto',
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.05,
                                        color: MarkazColors.muted,
                                      ),
                                    ),
                                  ],
                                )
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    shown,
                                    style: TextStyle(
                                      fontSize: isPhrase
                                          ? (landscape ? 11 : 12.5)
                                          : landscape
                                              ? 17
                                              : (_isArabicScript ? 21 : 17),
                                      fontWeight: FontWeight.w700,
                                      height: 1.1,
                                      fontFamily: _isArabicScript && !numbers
                                          ? 'Amiri'
                                          : 'Roboto',
                                      color: MarkazColors.ink,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      if (hasVariants)
                        Positioned(
                          top: 3,
                          right: 3,
                          child: Container(
                            width: 3.5,
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: MarkazColors.muted.withValues(alpha: .55),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionKey({
    String? label,
    IconData? icon,
    required VoidCallback onTap,
    int flex = 14,
    bool active = false,
    bool accent = false,
    bool flipIcon = false,
    double? customHeight,
    String? semanticLabel,
  }) {
    final bg = accent
        ? _kbActiveBlue
        : active
            ? _kbActiveBlue.withValues(alpha: .22)
            : _kbActionBg;
    final fg = accent
        ? Colors.white
        : active
            ? _kbActiveBlue
            : MarkazColors.ink;
    final h = customHeight ?? _keyHeight;

    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 2.5),
        child: Semantics(
          button: true,
          label: semanticLabel ?? label ?? '',
          child: Container(
            height: h,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(color: _kbShadow, offset: Offset(0, 1)),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Center(
                child: icon != null
                    ? (flipIcon
                        ? Transform.flip(
                            flipX: true,
                            child: Icon(icon, size: 19, color: fg))
                        : Icon(icon, size: 19, color: fg))
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            label ?? '',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: fg,
                              fontFamily: 'Roboto',
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _langPill(String code, String title) {
    final active = !numbers && language == code;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _selectLanguage(code),
      child: Container(
        height: landscape ? 24 : 29,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? _kbActiveBlue : _kbActionBg,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : MarkazColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _toolIconBtn(
      {required String tooltip,
      IconData? icon,
      String? text,
      required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: landscape ? 24 : 29,
          width: landscape ? 30 : 35,
          decoration: BoxDecoration(
            color: icon == Icons.keyboard_hide_outlined
                ? Colors.transparent
                : _kbActionBg,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: icon != null
              ? Icon(icon, size: 18, color: MarkazColors.ink)
              : Text(
                  text ?? '',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: MarkazColors.ink,
                  ),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          if (widget.controller.target == null) {
            variant = null;
            pressedPreview = null;
            hold?.cancel();
            return const SizedBox.shrink();
          }

          final arabicLetters = !numbers && language == 'ar';
          final pegonMode = !numbers && language == 'pegon';
          final latinLetters = !numbers && language == 'id';
          final multiline = widget.controller.multiline;

          final standardRows = numbers
              ? (_isArabicScript
                  ? arabicSymbolPages
                  : latinSymbolPages)[symbolPage]
              : language == 'ar'
                  ? arabicRows
                  : latinRows;

          final spaceLabel = language == 'ar'
              ? 'العربية'
              : language == 'pegon'
                  ? 'Pegon'
                  : 'Indonesia';

          return Material(
            color: _kbBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: Container(
              decoration: const BoxDecoration(
                color: _kbBg,
                border: Border(top: BorderSide(color: Color(0xFFCBD5E1))),
                borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height *
                          (landscape ? .62 : .52)),
                  child: SingleChildScrollView(
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.15,
                      child: Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 5, 4, 6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Toolbar atas ala Gboard SIAKAD: [العربية] [Pegon] [Indonesia] | [←] [→] [▼]
                                Padding(
                                  padding: const EdgeInsets.only(
                                      left: 2, right: 2, bottom: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(
                                            children: [
                                              _langPill('ar', 'العربية'),
                                              const SizedBox(width: 4),
                                              _langPill('pegon', 'Pegon'),
                                              const SizedBox(width: 4),
                                              _langPill('id', 'Indonesia'),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      _toolIconBtn(
                                        tooltip: 'Kursor ke kiri',
                                        text: '←',
                                        onTap: widget.controller.moveVisualLeft,
                                      ),
                                      const SizedBox(width: 4),
                                      _toolIconBtn(
                                        tooltip: 'Kursor ke kanan',
                                        text: '→',
                                        onTap:
                                            widget.controller.moveVisualRight,
                                      ),
                                      const SizedBox(width: 2),
                                      _toolIconBtn(
                                        tooltip: 'Tutup keyboard',
                                        icon: Icons.keyboard_hide_outlined,
                                        onTap: widget.controller.close,
                                      ),
                                    ],
                                  ),
                                ),

                                // Baris Harakat di atas huruf Arab (khusus العربية)
                                if (arabicLetters)
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Row(
                                      children: [
                                        for (final h in harakat)
                                          _charKey(
                                            value: h,
                                            bgColor: _kbHarakatBg,
                                            customHeight: landscape ? 26 : 33,
                                          ),
                                      ],
                                    ),
                                  ),

                                // Mode PEGON: 4 baris (Huruf atau Harokat Pegon)
                                if (pegonMode) ...[
                                  if (pegonHarokat)
                                    for (var rIdx = 0;
                                        rIdx < pegonHarokatRows.length;
                                        rIdx++)
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Row(
                                          children: [
                                            if (rIdx ==
                                                pegonHarokatRows.length - 1)
                                              _actionKey(
                                                label: 'Harokat',
                                                flex: 16,
                                                active: true,
                                                onTap: () => setState(() {
                                                  pegonHarokat = false;
                                                  variant = null;
                                                }),
                                              ),
                                            for (final item
                                                in pegonHarokatRows[rIdx])
                                              _charKey(
                                                value: item.value,
                                                displayText: item.display ??
                                                    keyDisplay(item.value),
                                                subLabel: item.subLabel,
                                                ariaLabel: item.label,
                                                isPhrase: item.isPhrase,
                                                flex: item.span * 10,
                                              ),
                                            if (rIdx ==
                                                pegonHarokatRows.length - 1)
                                              _actionKey(
                                                semanticLabel: 'Hapus',
                                                icon: Icons.backspace_outlined,
                                                flex: 14,
                                                flipIcon: true,
                                                onTap: widget.controller.delete,
                                              ),
                                          ],
                                        ),
                                      )
                                  else
                                    for (var rIdx = 0;
                                        rIdx < pegonRows.length;
                                        rIdx++)
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Row(
                                          children: [
                                            if (rIdx == pegonRows.length - 1)
                                              _actionKey(
                                                label: 'Harokat',
                                                flex: 16,
                                                onTap: () => setState(() {
                                                  pegonHarokat = true;
                                                  variant = null;
                                                }),
                                              ),
                                            for (final letter
                                                in pegonRows[rIdx])
                                              _charKey(value: letter, flex: 10),
                                            if (rIdx == pegonRows.length - 1)
                                              _actionKey(
                                                semanticLabel: 'Hapus',
                                                icon: Icons.backspace_outlined,
                                                flex: 14,
                                                flipIcon: true,
                                                onTap: widget.controller.delete,
                                              ),
                                          ],
                                        ),
                                      ),
                                ] else
                                  // Mode العربية / Indonesia / Simbol & Angka
                                  for (var rIdx = 0;
                                      rIdx < standardRows.length;
                                      rIdx++)
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: latinLetters && rIdx == 1
                                              ? MediaQuery.sizeOf(context)
                                                      .width *
                                                  0.045
                                              : 0,
                                        ),
                                        child: Row(
                                          children: [
                                            if (latinLetters &&
                                                rIdx == standardRows.length - 1)
                                              _actionKey(
                                                semanticLabel: 'Shift',
                                                icon: Icons.keyboard_capslock,
                                                flex: 15,
                                                active: shift,
                                                onTap: () => setState(() {
                                                  shift = !shift;
                                                  variant = null;
                                                }),
                                              ),
                                            if (numbers &&
                                                rIdx == standardRows.length - 1)
                                              _actionKey(
                                                label: symbolPage == 0
                                                    ? '1/2'
                                                    : '2/2',
                                                flex: 15,
                                                active: symbolPage == 1,
                                                onTap: () => setState(() {
                                                  symbolPage =
                                                      symbolPage == 0 ? 1 : 0;
                                                  variant = null;
                                                }),
                                              ),
                                            for (final letter
                                                in standardRows[rIdx])
                                              _charKey(
                                                value: letter,
                                                shifted: shift && latinLetters,
                                                flex: 10,
                                              ),
                                            if (rIdx == standardRows.length - 1)
                                              _actionKey(
                                                semanticLabel: 'Hapus',
                                                icon: _isArabicScript
                                                    ? Icons.backspace_outlined
                                                    : Icons.backspace,
                                                flex: 15,
                                                flipIcon: _isArabicScript,
                                                onTap: widget.controller.delete,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),

                                // Baris bawah Gboard SIAKAD:
                                // [؟٣٢١ / ?123] [، / , / ؛] [🌐] [Spasi] [؟ / .] [↵ / ✓]
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Row(
                                    children: [
                                      _actionKey(
                                        label: numbers
                                            ? (_isArabicScript ? 'أبج' : 'ABC')
                                            : (_isArabicScript
                                                ? '؟٣٢١'
                                                : '?123'),
                                        flex: 16,
                                        active: numbers,
                                        onTap: () => setState(() {
                                          numbers = !numbers;
                                          symbolPage = 0;
                                          variant = null;
                                        }),
                                      ),
                                      _charKey(
                                        value: numbers
                                            ? '/'
                                            : (pegonMode && pegonHarokat)
                                                ? '؛'
                                                : _isArabicScript
                                                    ? '،'
                                                    : ',',
                                        bgColor: _kbActionBg,
                                        flex: 10,
                                      ),
                                      _actionKey(
                                        semanticLabel: 'Ganti bahasa',
                                        icon: Icons.language_rounded,
                                        flex: 10,
                                        onTap: _toggleLanguage,
                                      ),
                                      _charKey(
                                        value: ' ',
                                        displayText: spaceLabel,
                                        ariaLabel: 'Spasi',
                                        isPhrase: true,
                                        flex: 42,
                                      ),
                                      _charKey(
                                        value: language == 'ar' ||
                                                (pegonMode && pegonHarokat)
                                            ? '؟'
                                            : '.',
                                        bgColor: _kbActionBg,
                                        flex: 10,
                                      ),
                                      _actionKey(
                                        semanticLabel: multiline
                                            ? 'Enter'
                                            : 'Selesai mengetik',
                                        icon: multiline
                                            ? Icons.keyboard_return
                                            : Icons.check_rounded,
                                        flex: 16,
                                        accent: true,
                                        onTap: () {
                                          if (multiline) {
                                            widget.controller.insert('\n');
                                          } else {
                                            widget.controller.close();
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Overlay variasi tekan-tahan tanpa mengubah tinggi keyboard
                          if (variant != null)
                            Positioned(
                              top: 4,
                              left: 6,
                              right: 6,
                              child: Material(
                                elevation: 4,
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: const Color(0xFFCBD5E1)),
                                  ),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final v in keyVariants[variant!] ??
                                            const [])
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(40, 36),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8),
                                            ),
                                            onPressed: () {
                                              widget.controller.insert(v);
                                              setState(() => variant = null);
                                            },
                                            child: Text(
                                              keyDisplay(v),
                                              style: const TextStyle(
                                                fontFamily: 'Amiri',
                                                fontSize: 22,
                                                color: MarkazColors.ink,
                                              ),
                                            ),
                                          ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              setState(() => variant = null),
                                          icon:
                                              const Icon(Icons.close, size: 18),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else if (pressedPreview != null)
                            Positioned(
                              top: 4,
                              left: 0,
                              right: 0,
                              child: IgnorePointer(
                                child: Center(
                                  child: Material(
                                    elevation: 3,
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 2),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color: const Color(0xFFCBD5E1)),
                                      ),
                                      child: Text(
                                        pressedPreview!,
                                        style: TextStyle(
                                          fontFamily: _isArabicScript
                                              ? 'Amiri'
                                              : 'Roboto',
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: MarkazColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
