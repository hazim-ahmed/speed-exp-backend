import { toDecimal } from './decimal';

const ONES = [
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

const TENS = [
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

const HUNDREDS = [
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

function convertBelow1000(num: number): string {
  if (num === 0) return '';
  const parts: string[] = [];
  const h = Math.floor(num / 100);
  const rem = num % 100;

  if (h > 0) {
    parts.push(HUNDREDS[h]);
  }
  if (rem > 0) {
    if (rem < 20) {
      parts.push(ONES[rem]);
    } else {
      const ones = rem % 10;
      const tens = Math.floor(rem / 10);
      if (ones > 0) {
        parts.push(`${ONES[ones]} و${TENS[tens]}`);
      } else {
        parts.push(TENS[tens]);
      }
    }
  }
  return parts.join(' و');
}

function scaleGroup(
  value: number,
  singular: string,
  dual: string,
  plural: string,
  largeSingular: string,
): string {
  if (value === 0) return '';
  if (value === 1) return singular;
  if (value === 2) return dual;
  const text = convertBelow1000(value);
  const mod100 = value % 100;
  if (mod100 >= 3 && mod100 <= 10) {
    return `${text} ${plural}`;
  }
  return `${text} ${largeSingular}`;
}

export function numberToArabicWords(integerValue: number): string {
  if (integerValue === 0) return 'صفر';

  const billions = Math.floor(integerValue / 1_000_000_000);
  const millions = Math.floor((integerValue % 1_000_000_000) / 1_000_000);
  const thousands = Math.floor((integerValue % 1_000_000) / 1_000);
  const rest = integerValue % 1_000;

  const groups: string[] = [];
  if (billions > 0) {
    groups.push(scaleGroup(billions, 'مليار', 'ملياران', 'مليارات', 'مليار'));
  }
  if (millions > 0) {
    groups.push(scaleGroup(millions, 'مليون', 'مليونان', 'ملايين', 'مليون'));
  }
  if (thousands > 0) {
    groups.push(scaleGroup(thousands, 'ألف', 'ألفان', 'آلاف', 'ألف'));
  }
  if (rest > 0) {
    groups.push(convertBelow1000(rest));
  }

  return groups.join(' و');
}

function formatRiyals(riyals: number): string {
  if (riyals === 0) return 'صفر ريال سعودي';
  if (riyals === 1) return 'ريال سعودي واحد';
  if (riyals === 2) return 'ريالان سعوديان';
  return `${numberToArabicWords(riyals)} ريال سعودي`;
}

function formatHalalas(halalas: number): string {
  if (halalas === 1) return 'هللة واحدة';
  if (halalas === 2) return 'هللتان';
  return `${numberToArabicWords(halalas)} هللة`;
}

export function tafqeetSar(amountStr: string): string {
  const dec = toDecimal(amountStr).toDecimalPlaces(2);
  const fixed = dec.toFixed(2);
  const [intPartStr, fracPartStr] = fixed.split('.');
  const riyals = Number(intPartStr);
  const halalas = Number(fracPartStr);

  const riyalText = formatRiyals(riyals);

  if (halalas > 0) {
    const halalaText = formatHalalas(halalas);
    return `${riyalText} و${halalaText} فقط لا غير`;
  }
  return `${riyalText} فقط لا غير`;
}
