/// Texto escrito con "letras de adorno" de Unicode (𝙲𝚛𝚒𝚜𝚝𝚒𝚊𝚗, Ｌｕｉｓ), que
/// algunos usan en los nombres de sus contactos, en letras normales.
///
/// Con ellas el buscador no encuentra el nombre y, en la web, el navegador
/// baja fuentes extra (casi 300 KB) solo para pintarlo.
String plainText(String text) {
  if (!text.runes.any((c) => c > 0x2FF)) return text;
  final out = StringBuffer();
  for (final code in text.runes) {
    out.write(_plain(code));
  }
  return _compose(out.toString());
}

String _plain(int code) {
  // Alfabetos matemáticos: 13 estilos de A-Z y a-z seguidos, y sus cifras.
  if (code >= 0x1D400 && code <= 0x1D6A3) {
    final i = (code - 0x1D400) % 52;
    return String.fromCharCode(i < 26 ? 0x41 + i : 0x61 + i - 26);
  }
  if (code >= 0x1D7CE && code <= 0x1D7FF) {
    return String.fromCharCode(0x30 + (code - 0x1D7CE) % 10);
  }
  // Ancho completo.
  if (code >= 0xFF01 && code <= 0xFF5E) {
    return String.fromCharCode(code - 0xFEE0);
  }
  // Letras en círculo o cuadro: Ⓐ ⓐ 🄰 🅐 🅰.
  if (code >= 0x24B6 && code <= 0x24E9) {
    return String.fromCharCode(0x41 + (code - 0x24B6) % 26);
  }
  if (code >= 0x1F130 && code <= 0x1F189 && (code - 0x1F130) % 32 < 26) {
    return String.fromCharCode(0x41 + (code - 0x1F130) % 32);
  }
  final small = _smallCaps.indexOf(String.fromCharCode(code));
  if (small >= 0) return _smallCapsPlain[small];
  return _letterlike[code] ?? String.fromCharCode(code);
}

const _smallCaps = 'ᴀʙᴄᴅᴇꜰɢʜɪᴊᴋʟᴍɴᴏᴘʀꜱᴛᴜᴠᴡʏᴢ';
const _smallCapsPlain = 'ABCDEFGHIJKLMNOPRSTUVWYZ';

/// Las que faltan en los alfabetos matemáticos porque ya existían.
const _letterlike = {
  0x210E: 'h', 0x212C: 'B', 0x2130: 'E', 0x2131: 'F', 0x210B: 'H',
  0x2110: 'I', 0x2112: 'L', 0x2133: 'M', 0x211B: 'R', 0x212F: 'e',
  0x210A: 'g', 0x2134: 'o', 0x212D: 'C', 0x210C: 'H', 0x2111: 'I',
  0x211C: 'R', 0x2128: 'Z', 0x2102: 'C', 0x210D: 'H', 0x2115: 'N',
  0x2119: 'P', 0x211A: 'Q', 0x211D: 'R', 0x2124: 'Z',
};

/// Letra + tilde suelta → letra con tilde (`a` + `´` → `á`).
String _compose(String text) => text.replaceAllMapped(
    RegExp('([aeiouAEIOUnN])([\u0301\u0303\u0308])'),
    (m) => _composed['${m[1]}${m[2]}'] ?? m[0]!);

const _composed = {
  'a\u0301': 'á', 'e\u0301': 'é', 'i\u0301': 'í', 'o\u0301': 'ó',
  'u\u0301': 'ú', 'A\u0301': 'Á', 'E\u0301': 'É', 'I\u0301': 'Í',
  'O\u0301': 'Ó', 'U\u0301': 'Ú', 'n\u0303': 'ñ', 'N\u0303': 'Ñ',
  'u\u0308': 'ü', 'U\u0308': 'Ü',
};

/// Nombre de un cliente tal como se guarda: EN MAYÚSCULAS, sin tildes (la Ñ se
/// conserva), sin emojis, símbolos (♡ ♤) ni letras de adorno. El servidor aplica la misma regla
/// (`client-name.decorator.ts`).
///
/// Vacío si no queda ninguna letra ni número (`.`, `♤`).
String clientName(String text) {
  final name = plainText(text)
        .replaceAll(_emoji, ' ')
        .toUpperCase()
        .replaceAllMapped(_latinMarks, (m) => m[1]!)
        .split('')
        .map((char) {
          final i = _accented.indexOf(char);
          return i < 0 ? char : _unaccented[i];
        })
        .join()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  return _letterOrDigit.hasMatch(name) ? name : '';
}

/// `false` si en vez de un nombre hay solo signos o un teléfono.
bool hasLetters(String name) => _letter.hasMatch(name);

final _letter = RegExp(r'\p{L}', unicode: true);
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// El nombre guardado en mayúsculas, para los mensajes que lee el cliente:
/// `MARIA DE LOS ANGELES` → `Maria de los Angeles`.
/// Vacío si no tiene letras ([hasLetters]).
String friendlyName(String name) {
  if (!hasLetters(name)) return '';
  if (name != name.toUpperCase()) return name;
  const linkers = {'de', 'del', 'la', 'las', 'los', 'y'};
  final words = name.toLowerCase().split(' ');
  return [
    for (final (i, word) in words.indexed)
      i > 0 && linkers.contains(word)
          ? word
          : word.replaceAllMapped(RegExp(r"(^|[-'.])(\p{L})", unicode: true),
              (m) => m[0]!.toUpperCase()),
  ].join(' ');
}

/// Emojis y símbolos (menos el ° de `N°`), con lo que los acompaña: tono de piel, banderas, uniones.
final _emoji = RegExp(
    r'(?!°)[\p{So}\p{Extended_Pictographic}\p{Emoji_Modifier}\p{Regional_Indicator}'
    r'\u200D\u20E3\uFE0E\uFE0F\u{E0020}-\u{E007F}]',
    unicode: true);

/// Tildes sueltas detrás de una letra latina.
final _latinMarks = RegExp(r'(\p{Script=Latin})\p{M}+', unicode: true);

const _accented =
    'ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÒÓÔÕÖÙÚÛÜÝĀĂĄĆĈĊČĎĒĔĖĘĚĜĞĠĢĤĨĪĬĮİĴĶĹĻĽŃŅŇŌŎŐŔ'
    'ŖŘŚŜŞŠŢŤŨŪŬŮŰŲŴŶŸŹŻŽƠƯǍǏǑǓǕǗǙǛǞǠǦǨǪǬǴǸǺȀȂȄȆȈȊȌȎȐȒȔȖȘȚȞȦȨȪȬȮȰ'
    'Ȳ';
const _unaccented =
    'AAAAAACEEEEIIIIOOOOOUUUUYAAACCCCDEEEEEGGGGHIIIIIJKLLLNNNOOOR'
    'RRSSSSTTUUUUUUWYYZZZOUAIOUUUUUAAGKOOGNAAAEEIIOORRUUSTHAEOOOO'
    'Y';
