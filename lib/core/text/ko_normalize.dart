/// Korean text normalization for TTS.
///
/// Faithfully ports `web/ko-normalize.js` from `csnam-nature/TextToSpeech`
/// so numbers, dates, times, phone numbers, units, currencies, ranges,
/// English acronyms, and user-defined dictionary entries are converted into
/// natural spoken Korean before synthesis.
class KoNormalize {
  static const List<String> _d = [
    '영', '일', '이', '삼', '사', '오', '육', '칠', '팔', '구',
  ];
  static const List<String> _digitRead = [
    '공', '일', '이', '삼', '사', '오', '육', '칠', '팔', '구',
  ];

  static const List<String> _tens = [
    '', '열', '스물', '서른', '마흔', '쉰', '예순', '일흔', '여든', '아흔',
  ];
  static const List<String> _ones = [
    '', '한', '두', '세', '네', '다섯', '여섯', '일곱', '여덟', '아홉',
  ];

  static const String _nativeCounters =
      '시간|시|개|명|살|마리|잔|권|병|벌|채|켤레|송이|그루|군데|가지|곳|달|장|통|줄|척|자루|쌍|대';

  static final RegExp _nativeRe = RegExp(
    '(\\d{1,3}(?:,\\d{3})+|\\d+)\\s?($_nativeCounters)',
  );

  static const Map<String, String> _notCounter = {
    '개': '월',
    '달': '러',
    '시': '장청각',
    '대': '표학교',
    '병': '원',
    '장': '소',
    '통': '화',
    '명': '절',
    '살': '균',
  };

  static const List<List<String>> _units = [
    ['kWh', '킬로와트시'],
    ['MWh', '메가와트시'],
    ['Wh', '와트시'],
    ['kW', '킬로와트'],
    ['MW', '메가와트'],
    ['km/h', '킬로미터 퍼 아워'],
    ['km', '킬로미터'],
    ['cm', '센티미터'],
    ['mm', '밀리미터'],
    ['m²', '제곱미터'],
    ['㎡', '제곱미터'],
    ['kg', '킬로그램'],
    ['mg', '밀리그램'],
    ['ml', '밀리리터'],
    ['mL', '밀리리터'],
    ['L', '리터'],
    ['℃', '도'],
    ['°C', '도'],
    ['°', '도'],
    ['%', '퍼센트'],
    ['GB', '기가바이트'],
    ['MB', '메가바이트'],
    ['TB', '테라바이트'],
    ['Hz', '헤르츠'],
    ['kV', '킬로볼트'],
    ['V', '볼트'],
    ['mA', '밀리암페어'],
    ['A', '암페어'],
    ['W', '와트'],
    ['m', '미터'],
    ['g', '그램'],
  ];

  static final Map<String, String> _unitMap = {
    for (final u in _units) u[0]: u[1],
  };

  static final List<String> _rangeUnits = () {
    final list =
        '$_nativeCounters|개월|원|달러|분|초|일|년|주|층|회|도|퍼센트|세|kWh|kW|km|kg|cm|mm|%|℃|°C'
            .split('|');
    list.sort((a, b) => b.length.compareTo(a.length));
    return list;
  }();

  static final RegExp _rangeRe = RegExp(
    '(\\d[\\d,.]*)\\s?[~∼]\\s?(\\d[\\d,.]*)\\s?(${_rangeUnits.map(RegExp.escape).join('|')})?',
  );

  static final RegExp _unitRe = RegExp(
    '(\\d{1,3}(?:,\\d{3})+|\\d+)(\\.\\d+)?\\s?(${_units.map((u) => RegExp.escape(u[0])).join('|')})(?![A-Za-z])',
  );

  static const Map<String, String> _letters = {
    'A': '에이', 'B': '비', 'C': '씨', 'D': '디', 'E': '이', 'F': '에프',
    'G': '지', 'H': '에이치', 'I': '아이', 'J': '제이', 'K': '케이', 'L': '엘',
    'M': '엠', 'N': '엔', 'O': '오', 'P': '피', 'Q': '큐', 'R': '알',
    'S': '에스', 'T': '티', 'U': '유', 'V': '브이', 'W': '더블유', 'X': '엑스',
    'Y': '와이', 'Z': '지',
  };

  static const Map<String, String> _week = {
    '월': '월요일',
    '화': '화요일',
    '수': '수요일',
    '목': '목요일',
    '금': '금요일',
    '토': '토요일',
    '일': '일요일',
  };

  static const String defaultDict = 'OCPP=오씨피피\nWi-Fi=와이파이\napp=앱';

  static String _sinoSmall(int n) {
    final buf = StringBuffer();
    const units = ['천', '백', '십', ''];
    const div = [1000, 100, 10, 1];
    for (var i = 0; i < 4; i++) {
      final d = (n ~/ div[i]) % 10;
      if (d == 0) continue;
      if (!(d == 1 && i < 3)) {
        buf.write(_d[d]);
      }
      buf.write(units[i]);
    }
    return buf.toString();
  }

  /// Sino-Korean cardinal reading: 15000 -> '만 오천', 2026 -> '이천이십육'.
  static String sino(String numStr) {
    var s = numStr.replaceAll(',', '');
    if (!RegExp(r'^\d+$').hasMatch(s)) return s;
    s = s.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (s == '0') return '영';
    if (s.length > 20) return digits(s);
    const big = ['', '만', '억', '조', '경'];
    final parts = <String>[];
    for (var g = 0; s.isNotEmpty; g++) {
      final start = s.length >= 4 ? s.length - 4 : 0;
      final chunk = int.parse(s.substring(start));
      s = s.substring(0, start);
      if (chunk > 0) {
        final head = (g == 1 && chunk == 1) ? '' : _sinoSmall(chunk);
        parts.insert(0, '$head${big[g]}');
      }
    }
    return parts.join(' ');
  }

  /// Digit-by-digit reading (phone numbers / leading-zero codes): 010 -> '공일공'.
  static String digits(String s) {
    final cleaned = s.replaceAll(RegExp(r'\D'), '');
    final buf = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      buf.write(_digitRead[int.parse(cleaned[i])]);
    }
    return buf.toString();
  }

  /// Decimal reading: 3.14 -> '삼 점 일사'.
  static String decimal(String numStr) {
    final p = numStr.replaceAll(',', '').split('.');
    var r = sino(p[0]);
    if (p.length > 1 && p[1].isNotEmpty) {
      final frac = p[1].split('').map((c) => _d[int.parse(c)]).join();
      r = '$r 점 $frac';
    }
    return r;
  }

  /// Native Korean determiner reading: 1 -> '한', 20 -> '스무', 21 -> '스물한'.
  static String native(int n) {
    if (n <= 0) return '영';
    if (n >= 100) {
      final rest = n % 100;
      final head = sino('${n - rest}');
      return rest > 0 ? '$head${native(rest)}' : head;
    }
    if (n == 20) return '스무';
    return '${_tens[n ~/ 10]}${_ones[n % 10]}';
  }

  static String _month(int n) {
    if (n == 6) return '유';
    if (n == 10) return '시';
    return sino('$n');
  }

  /// Parses `word=reading` dictionary lines sorted by key length descending.
  static List<MapEntry<String, String>> parseDict(String? text) {
    final list = <MapEntry<String, String>>[];
    for (final line in (text ?? '').split('\n')) {
      final i = line.indexOf('=');
      if (i < 1) continue;
      final k = line.substring(0, i).trim();
      final v = line.substring(i + 1).trim();
      if (k.isNotEmpty) list.add(MapEntry(k, v));
    }
    list.sort((a, b) => b.key.length.compareTo(a.key.length));
    return list;
  }

  static String _hourText(int h, int m, int? s) {
    var pre = '';
    var hh = h;
    if (h == 0) {
      pre = '밤 ';
      hh = 12;
    } else if (h == 12) {
      pre = '낮 ';
    } else if (h > 12 && h < 24) {
      pre = '오후 ';
      hh = h - 12;
    }
    final buf = StringBuffer('$pre${native(hh)} 시');
    if (m > 0) buf.write(' ${sino('$m')} 분');
    if (s != null && s > 0) buf.write(' ${sino('$s')} 초');
    return buf.toString();
  }

  /// Normalizes Korean text into spoken Hangul for TTS engines.
  static String normalize(
    String input, {
    String? dict,
    bool spellCaps = true,
  }) {
    var t = input;

    // 1) User reading dictionary (applied first)
    for (final p in parseDict(dict)) {
      final isAlnum = RegExp(r'^[A-Za-z0-9]+$').hasMatch(p.key);
      if (isAlnum) {
        final re = RegExp(
          '(^|[^A-Za-z0-9])${RegExp.escape(p.key)}(?![A-Za-z0-9])',
        );
        t = t.replaceAllMapped(re, (m) => '${m.group(1)}${p.value}');
      } else {
        t = t.replaceAll(p.key, p.value);
      }
    }

    // 2) Dates: 2026-12-15, 2026.12.15, 2026/12/15 (+ optional weekday)
    t = t.replaceAllMapped(
      RegExp(r'(\d{4})[-./](\d{1,2})[-./](\d{1,2})\.?(?:\s?\(([월화수목금토일])\))?'),
      (m) {
        final y = m.group(1)!;
        final mo = int.parse(m.group(2)!);
        final d = int.parse(m.group(3)!);
        final w = m.group(4);
        final weekPart = w != null ? ' ${_week[w]}' : '';
        return '${sino(y)} 년 ${_month(mo)} 월 ${sino('$d')} 일$weekPart';
      },
    );
    t = t.replaceAllMapped(
      RegExp(r'\(([월화수목금토일])\)'),
      (m) => ' ${_week[m.group(1)!]}',
    );

    // 3) Times: 14:30, 09:05:10
    t = t.replaceAllMapped(
      RegExp(r'(^|[^\d:])([01]?\d|2[0-4]):([0-5]\d)(?::([0-5]\d))?(?![\d:])'),
      (m) {
        final a = m.group(1)!;
        final h = int.parse(m.group(2)!);
        final min = int.parse(m.group(3)!);
        final sec = m.group(4) != null ? int.parse(m.group(4)!) : null;
        return '$a${_hourText(h, min, sec)}';
      },
    );

    // 4) Phone numbers: 010-1234-5678, 02-123-4567, 1588-1234
    t = t.replaceAllMapped(
      RegExp(r'(^|[^\d-])(0\d{1,2})-(\d{3,4})-(\d{4})(?![\d-])'),
      (m) =>
          '${m.group(1)}${digits(m.group(2)!)}, ${digits(m.group(3)!)}, ${digits(m.group(4)!)}',
    );
    t = t.replaceAllMapped(
      RegExp(r'(^|[^\d-])(1[5-9]\d{2})-(\d{4})(?![\d-])'),
      (m) => '${m.group(1)}${digits(m.group(2)!)}, ${digits(m.group(3)!)}',
    );

    // Negative numbers: -5℃ -> 마이너스 오 도
    t = t.replaceAllMapped(
      RegExp(r'(^|[\s(])-(?=\d)'),
      (m) => '${m.group(1)}마이너스 ',
    );

    // 5) Currency symbols: ₩15,000 / $3.5
    t = t.replaceAllMapped(
      RegExp(r'₩\s?(\d[\d,]*)'),
      (m) => '${m.group(1)}원',
    );
    t = t.replaceAllMapped(
      RegExp(r'\$\s?(\d[\d,]*(?:\.\d+)?)'),
      (m) => '${m.group(1)} 달러',
    );

    // 6) Ranges: 3~5개 -> 세 개에서 다섯 개
    t = t.replaceAllMapped(_rangeRe, (m) {
      final a = m.group(1)!;
      final b = m.group(2)!;
      final unit = m.group(3);
      if (unit != null && unit.isNotEmpty) {
        return '$a$unit에서 $b$unit';
      }
      return '$a에서 $b';
    });

    // 7) Ordinals & frequency counts
    t = t.replaceAllMapped(RegExp(r'(\d+)\s?번째'), (m) {
      final n = int.parse(m.group(1)!);
      return '${n == 1 ? '첫' : native(n)} 번째';
    });
    t = t.replaceAllMapped(
      RegExp(r'(\d+)\s?번(?=\s?(씩|더|만|정도|이나|밖에|쯤|도|은|을|이고|이에요|입니다|했|하))'),
      (m) => '${native(int.parse(m.group(1)!))} 번',
    );

    // 8) Months: 6월 -> 유월, 10월 -> 시월
    t = t.replaceAllMapped(RegExp(r'(\d{1,2})\s?월(?![가-힣]*요일)'), (m) {
      final raw = m.group(1)!;
      final n = int.parse(raw);
      return n >= 1 && n <= 12 ? '${_month(n)}월' : '${sino(raw)}월';
    });

    // 9) Native counters: 3개, 2명, 5시 30분, 1시간, 20살
    final beforeNative = t;
    t = beforeNative.replaceAllMapped(_nativeRe, (m) {
      final all = m.group(0)!;
      final n = m.group(1)!;
      final c = m.group(2)!;
      final next = m.end < beforeNative.length ? beforeNative[m.end] : '';
      final blocked = _notCounter[c];
      if (next.isNotEmpty && blocked != null && blocked.contains(next)) {
        return all;
      }
      final v = int.parse(n.replaceAll(',', ''));
      if (c == '대' && v >= 10 && v % 10 == 0) return '${sino(n)} 대';
      if (c == '시' && v > 24) return '${sino(n)} 시';
      if (v > 9999) return '${sino(n)} $c';
      return '${native(v)} $c';
    });

    // 10) Unit symbols: 7kWh, 3.5%, 25℃, 120km
    t = t.replaceAllMapped(_unitRe, (m) {
      final n = m.group(1)!;
      final dec = m.group(2) ?? '';
      final u = m.group(3)!;
      return '${decimal('$n$dec')} ${_unitMap[u]}';
    });

    // 11) Amounts: 15,000원 -> 만 오천 원
    t = t.replaceAllMapped(
      RegExp(r'(\d{1,3}(?:,\d{3})+|\d+)(\.\d+)?\s?(원|달러|엔|위안|유로)'),
      (m) => '${decimal('${m.group(1)!}${m.group(2) ?? ''}')} ${m.group(3)!}',
    );

    // 12) Remaining numbers -> Sino-Korean (leading-zero codes digit-by-digit)
    t = t.replaceAllMapped(RegExp(r'(\d{1,3}(?:,\d{3})+|\d+)(\.\d+)?'), (m) {
      final n = m.group(1)!;
      final dec = m.group(2);
      if (dec == null &&
          n.length > 1 &&
          n.startsWith('0') &&
          !n.contains(',')) {
        return digits(n);
      }
      return decimal('$n${dec ?? ''}');
    });

    // 13) Uppercase English acronyms (2..5 letters): QR -> 큐알
    if (spellCaps) {
      t = t.replaceAllMapped(
        RegExp(r'(^|[^A-Za-z])([A-Z]{2,5})(?![A-Za-z])'),
        (m) {
          final a = m.group(1)!;
          final w = m.group(2)!;
          final spelled = w.split('').map((c) => _letters[c] ?? c).join();
          return '$a$spelled';
        },
      );
    }

    // 14) Remaining symbols
    t = t
        .replaceAll(RegExp(r'\s?&\s?'), ' 앤 ')
        .replaceAll(RegExp(r'\s?\+\s?(?=[가-힣\d])'), ' 플러스 ')
        .replaceAll(RegExp(r'[*#_]{2,}'), ' ');

    return t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  }
}
