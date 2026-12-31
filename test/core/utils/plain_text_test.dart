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

  test('un cliente se guarda con el nombre en letras normales', () {
    final client = ClientRules.normalize(const ClientEntity(
        name: '𝙲𝚛𝚒𝚜𝚝𝚒𝚊𝚗', lastname: 'Ragonvalia', phone: '3001234567'));
    expect(client.fullName, 'Cristian Ragonvalia');
  });
}
