import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/utils/plain_text.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/domain/usecases/client_rules.dart';

void main() {
  test('letras de adorno → letras normales', () {
    expect(plainText('𝙲𝚛𝚒𝚜𝚝𝚒𝚊𝚗 𝙶𝚘𝚗𝚣𝚊́𝚕𝚎𝚣'), 'Cristian González');
    expect(plainText('𝐀𝐧𝐚 𝓛𝓾𝓲𝓼𝓪 𝔐𝔞𝔯 𝟚𝟜'), 'Ana Luisa Mar 24');
    expect(plainText('Ｌｕｉｓ'), 'Luis');
    expect(plainText('ℋ𝑒𝓁𝑒𝓃'), 'Helen');
  });

  test('lo normal, los emojis y otros alfabetos no se tocan', () {
    for (final text in ['María Ñáñez', 'Ana 💅', 'Ольга', '李', '']) {
      expect(plainText(text), text);
    }
  });

  test('un cliente se guarda en mayúsculas y sin tildes', () {
    final client = ClientRules.normalize(const ClientEntity(
        name: '𝙲𝚛𝚒𝚜𝚝𝚒𝚊𝚗', lastname: 'Ragonvalía', phone: '3001234567'));
    expect(client.fullName, 'CRISTIAN RAGONVALIA');
  });

  test('nombre de cliente: mayúsculas, sin tildes ni emojis, con Ñ', () {
    const cases = {
      'María Ñáñez': 'MARIA ÑAÑEZ',
      '𝙲𝚛𝚒𝚜𝚝𝚒𝚊𝚗 𝙶𝚘𝚗𝚣𝚊́𝚕𝚎𝚣': 'CRISTIAN GONZALEZ',
      'Ｌｕｉｓ 𝓛𝓾𝓲𝓼𝓪 Ⓐⓝⓐ 🅐🅝🅐 🄰🄽🄰 🅰🅽🅰 ᴍᴀʀɪᴀ':
          'LUIS LUISA ANA ANA ANA ANA MARIA',
      'Jose\u0301 Nun\u0303ez': 'JOSE NU\u00d1EZ',
      '  Ana💅Sofi 👩🏽‍🦰❤️ 🇨🇴 1️⃣ ': 'ANA SOFI 1',
      'Argüello': 'ARGUELLO',
      'Karla 2 ♡ ★': 'KARLA 2',
      'Apto N° 5': 'APTO N° 5',
      '.': '',
      '♤': '',
      'Ольга Й': 'ОЛЬГА Й',
      "D'Angelo #2 * .": "D'ANGELO #2 * .",
    };
    cases.forEach((text, saved) => expect(clientName(text), saved));
  });

  test('contacto con solo emojis: queda su número', () {
    final client = ClientRules.normalize(const ClientEntity(
        name: '💅', lastname: '', phone: '300 123 4567', isFromDevice: true));
    expect(client.name, '3001234567');
    expect(client.fullName, 'SIN NOMBRE');
  });

  test('en los mensajes al cliente no va en mayúsculas', () {
    expect(friendlyName('MARIA DE LOS ANGELES'), 'Maria de los Angeles');
    expect(friendlyName('ÑAÑEZ'), 'Ñañez');
    expect(friendlyName('+57 313 4502570'), '');
  });
}
