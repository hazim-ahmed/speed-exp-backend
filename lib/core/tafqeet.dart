const List<String> _ones = [
  '',
  'واحد',
  'اثنان',
  'ثلاثة',
  'أربعة',
  'خمسة',
  'ستة',
  'سبعة',
  'ثمانية',
  'تسعة',
  'عشرة',
  'أحد عشر',
  'اثنا عشر',
  'ثلاثة عشر',
  'أربعة عشر',
  'خمسة عشر',
  'ستة عشر',
  'سبعة عشر',
  'ثمانية عشر',
  'تسعة عشر',
];

const List<String> _tens = [
  '',
  '',
  'عشرون',
  'ثلاثون',
  'أربعون',
  'خمسون',
  'ستون',
  'سبعون',
  'ثمانون',
  'تسعون',
];

const List<String> _hundreds = [
  '',
  'مائة',
  'مائتان',
  'ثلاثمائة',
  'أربعمائة',
  'خمسمائة',
  'ستمائة',
  'سبعمائة',
  'ثمانمائة',
  'تسعمائة',
];

String _convertBelow1000(int num) {
  if (num == 0) return '';
  final parts = <String>[];
  final h = num ~/ 100;
  final rem = num % 100;

  if (h > 0) parts.add(_hundreds[h]);
  if (rem > 0) {
    if (rem < 20) {
      parts.add(_ones[rem]);
    } else {
      final ones = rem % 10;
      final tens = rem ~/ 10;
      if (ones > 0) {
        parts.add('${_ones[ones]} و${_tens[tens]}');
      } else {
        parts.add(_tens[tens]);
      }
    }
  }
  return parts.join(' و');
}

String _scaleGroup(
  int value,
  String singular,
  String dual,
  String plural,
  String largeSingular,
) {
  if (value == 0) return '';
  if (value == 1) return singular;
  if (value == 2) return dual;
  final text = _convertBelow1000(value);
  final mod100 = value % 100;
  if (mod100 >= 3 && mod100 <= 10) {
    return '$text $plural';
  }
  return '$text $largeSingular';
}

String numberToArabicWords(int integerValue) {
  if (integerValue == 0) return 'صفر';

  final billions = integerValue ~/ 1000000000;
  final millions = (integerValue % 1000000000) ~/ 1000000;
  final thousands = (integerValue % 1000000) ~/ 1000;
  final rest = integerValue % 1000;

  final groups = <String>[];
  if (billions > 0) {
    groups.add(_scaleGroup(billions, 'مليار', 'ملياران', 'مليارات', 'مليار'));
  }
  if (millions > 0) {
    groups.add(_scaleGroup(millions, 'مليون', 'مليونان', 'ملايين', 'مليون'));
  }
  if (thousands > 0) {
    groups.add(_scaleGroup(thousands, 'ألف', 'ألفان', 'آلاف', 'ألف'));
  }
  if (rest > 0) {
    groups.add(_convertBelow1000(rest));
  }

  return groups.join(' و');
}

String tafqeetSar(String amountStr) {
  final parsed = double.tryParse(amountStr.trim()) ?? 0.0;
  final totalHalalas = (parsed * 100).round().abs();
  final riyals = totalHalalas ~/ 100;
  final halalas = totalHalalas % 100;

  final String riyalText;
  if (riyals == 0) {
    riyalText = 'صفر ريال سعودي';
  } else if (riyals == 1) {
    riyalText = 'ريال سعودي واحد';
  } else if (riyals == 2) {
    riyalText = 'ريالان سعوديان';
  } else {
    riyalText = '${numberToArabicWords(riyals)} ريال سعودي';
  }

  if (halalas > 0) {
    final String halalaText;
    if (halalas == 1) {
      halalaText = 'هللة واحدة';
    } else if (halalas == 2) {
      halalaText = 'هللتان';
    } else {
      halalaText = '${numberToArabicWords(halalas)} هللة';
    }
    return '$riyalText و$halalaText فقط لا غير';
  }
  return '$riyalText فقط لا غير';
}
