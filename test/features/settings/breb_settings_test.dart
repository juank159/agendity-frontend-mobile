import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/network/api_client.dart';
import 'package:login_signup/core/session/session_repository.dart';
import 'package:login_signup/core/session/session_service.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:login_signup/features/settings/data/datasources/settings_remote_datasource.dart';
import 'package:login_signup/features/settings/data/models/business_settings_model.dart';
import 'package:login_signup/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:login_signup/features/settings/domain/entities/business_settings.dart';
import 'package:login_signup/features/settings/domain/failures/settings_failures.dart';
import 'package:login_signup/features/settings/domain/usecases/breb_settings_rules.dart';
import 'package:login_signup/features/settings/domain/usecases/get_breb_settings_usecase.dart';
import 'package:login_signup/features/settings/domain/usecases/update_breb_settings_usecase.dart';

import '../../core/network/fake_http_client_adapter.dart';
import '../../core/session/memory_token_store.dart';

Failure? leftOf(Either<Failure, Object?> result) =>
    result.fold((f) => f, (_) => null);

T rightOf<T>(Either<Failure, T> result) =>
    result.getOrElse(() => throw StateError('Left: ${leftOf(result)}'));

/// `GET /settings` con llaves Bre-B (`brebSettingsView` del backend).
const backendSettings = {
  'timezone': 'America/Bogota',
  'name': 'Cejas Luna',
  'breb': {
    'llaves': [
      {
        'id': 'k1',
        'label': 'Nequi',
        'llave': '@cejasluna',
        'qr_template': '00020101021126…',
      },
      {'id': 'k2', 'label': 'Bancolombia', 'llave': '3001234567'},
    ],
    'notify_all_payments': true,
  },
};

const nequi = BrebLlave(
    id: 'k1', label: 'Nequi', llave: '@cejasluna', qrTemplate: '00020101021126…');
const bancolombia =
    BrebLlave(id: 'k2', label: 'Bancolombia', llave: '3001234567');

void main() {
  late FakeHttpClientAdapter adapter;
  late SettingsRepositoryImpl repository;

  setUp(() {
    adapter = FakeHttpClientAdapter((_) => jsonBody(200, backendSettings));
    final tokens = MemoryTokenStore('jwt');
    repository = SettingsRepositoryImpl(
      remote: SettingsRemoteDataSourceImpl(buildApiClient(
        baseUrl: 'http://api.test/api',
        tokenStore: tokens,
        httpClientAdapter: adapter,
        retryDelay: (_) => Duration.zero,
        enableLogs: false,
      )),
      session: SessionService(
          tokenStore: tokens,
          repository: SessionRepository(tokens),
          timeZoneStore: MemoryTimeZoneStore()),
    );
  });

  tearDown(BusinessTimeZone.reset);

  group('BusinessSettingsModel.breb', () {
    test('llaves en su orden y "que suene todo pago"', () {
      final breb = BusinessSettingsModel.fromJson(backendSettings).toEntity().breb;
      expect(breb,
          const BrebSettings(llaves: [nequi, bancolombia], notifyAllPayments: true));
      expect(breb.hasLlaves, isTrue);
      expect(breb.llaves.first.hasQrTemplate, isTrue);
      expect(breb.llaves.last.hasQrTemplate, isFalse);
    });

    test('sin breb, null o con otra forma = sin llaves', () {
      for (final raw in [null, 'x', <String, dynamic>{}, {'llaves': 'x'}]) {
        final settings = BusinessSettingsModel.fromJson(
            {'timezone': 'America/Bogota', 'breb': raw}).toEntity();
        expect(settings.breb, BrebSettings.empty, reason: '$raw');
      }
      expect(
          BusinessSettingsModel.fromJson({'timezone': 'America/Bogota'}).breb,
          BrebSettings.empty);
      expect(BrebSettings.empty.hasLlaves, isFalse);
    });

    test('llaves sin id o sin llave se descartan; solo true exacto avisa todo',
        () {
      final breb = BusinessSettingsModel.fromJson({
        'timezone': 'America/Bogota',
        'breb': {
          'llaves': [
            {'label': 'Sin id', 'llave': '@a'},
            {'id': 'k9', 'label': 'Sin llave', 'llave': ' '},
            {'id': 'k3', 'llave': '@ok'},
            7,
          ],
          'notify_all_payments': 'true',
        },
      }).breb;
      expect(breb.llaves, const [BrebLlave(id: 'k3', llave: '@ok')]);
      expect(breb.notifyAllPayments, isFalse);
    });

    test('cuerpo del PATCH: qr_template solo si hay', () {
      expect(
          BusinessSettingsModel.brebUpdate(const BrebSettings(
              llaves: [nequi, bancolombia], notifyAllPayments: true)),
          {
            'breb': {
              'llaves': [
                {
                  'id': 'k1',
                  'label': 'Nequi',
                  'llave': '@cejasluna',
                  'qr_template': '00020101021126…',
                },
                {'id': 'k2', 'label': 'Bancolombia', 'llave': '3001234567'},
              ],
              'notify_all_payments': true,
            },
          });
      expect(BusinessSettingsModel.brebUpdate(BrebSettings.empty), {
        'breb': {'llaves': <Object>[], 'notify_all_payments': false},
      });
    });

    test('toJson conserva las llaves (se guarda en local tras el PATCH)', () {
      final json = BusinessSettingsModel.fromJson(backendSettings).toJson();
      expect(BusinessSettingsModel.fromJson(json).breb,
          const BrebSettings(llaves: [nequi, bancolombia], notifyAllPayments: true));
    });
  });

  group('leer las llaves (GET /settings, siempre del servidor)', () {
    test('devuelve la sección breb', () async {
      final breb = rightOf(await GetBrebSettingsUseCase(repository)(NoParams()));
      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.uri.path, '/api/settings');
      expect(breb.llaves, const [nequi, bancolombia]);
      expect(breb.notifyAllPayments, isTrue);
    });

    test('sin conexión → NetworkFailure', () async {
      adapter.handler = connectionError;
      expect(leftOf(await GetBrebSettingsUseCase(repository)(NoParams())),
          isA<NetworkFailure>());
    });
  });

  group('guardar las llaves (PATCH /settings {breb})', () {
    test('recorta, descarta las filas sin llave y nombra las sin nombre',
        () async {
      final saved = rightOf(await UpdateBrebSettingsUseCase(repository)(
          const BrebSettings(llaves: [
        BrebLlave(id: 'k1', label: ' Nequi ', llave: ' @cejasluna '),
        BrebLlave(id: 'k2', label: 'Vacía', llave: '   '),
        BrebLlave(id: 'k3', label: '', llave: '3001234567', qrTemplate: '  '),
      ], notifyAllPayments: true)));
      final request = adapter.requests.single;
      expect(request.method, 'PATCH');
      expect(request.uri.path, '/api/settings');
      expect(request.data, {
        'breb': {
          'llaves': [
            {'id': 'k1', 'label': 'Nequi', 'llave': '@cejasluna'},
            {'id': 'k3', 'label': 'Llave', 'llave': '3001234567'},
          ],
          'notify_all_payments': true,
        },
      });
      expect(saved.breb.llaves, const [nequi, bancolombia],
          reason: 'devuelve lo que guardó el servidor');
    });

    test('fuera de las reglas del backend → failure sin llamar', () async {
      final tooMany = BrebSettings(llaves: [
        for (var i = 0; i <= BrebSettingsRules.maxLlaves; i++)
          BrebLlave(id: 'k$i', label: 'L', llave: '@$i'),
      ]);
      final cases = <BrebSettings>[
        tooMany,
        const BrebSettings(llaves: [
          BrebLlave(id: 'k1', llave: '@a'),
          BrebLlave(id: 'k1', llave: '@b'),
        ]),
        const BrebSettings(llaves: [BrebLlave(id: ' ', llave: '@a')]),
        BrebSettings(llaves: [BrebLlave(id: 'k1', label: 'L' * 61, llave: '@a')]),
        BrebSettings(llaves: [BrebLlave(id: 'k1', llave: '@' * 256)]),
        BrebSettings(llaves: [
          BrebLlave(id: 'k1', llave: '@a', qrTemplate: '0' * 2001),
        ]),
      ];
      for (final settings in cases) {
        expect(leftOf(await UpdateBrebSettingsUseCase(repository)(settings)),
            isA<InvalidBrebSettingsFailure>());
      }
      expect(adapter.requests, isEmpty);
    });

    test('20 llaves y los largos máximos sí pasan', () {
      final settings = BrebSettings(llaves: [
        for (var i = 0; i < BrebSettingsRules.maxLlaves; i++)
          BrebLlave(
              id: 'k$i',
              label: 'L' * 60,
              llave: '@' * 255,
              qrTemplate: '0' * 2000),
      ]);
      expect(BrebSettingsRules.check(settings), isNull);
    });

    test('Employee (403) → ForbiddenFailure', () async {
      adapter.handler = (_) => jsonBody(403,
          {'statusCode': 403, 'code': 'FORBIDDEN', 'message': 'Sin permiso'});
      expect(
          leftOf(await UpdateBrebSettingsUseCase(repository)(
              const BrebSettings(llaves: [nequi]))),
          isA<ForbiddenFailure>());
    });

    test('sin conexión → NetworkFailure (no se encola)', () async {
      adapter.handler = connectionError;
      expect(
          leftOf(await UpdateBrebSettingsUseCase(repository)(
              const BrebSettings(llaves: [nequi]))),
          isA<NetworkFailure>());
    });
  });

  test('BrebSettingsRules.newId: único y estable por instante', () {
    final at = DateTime.utc(2026, 12, 20, 10);
    expect(BrebSettingsRules.newId(clock: () => at),
        at.microsecondsSinceEpoch.toString());
    expect(BrebSettingsRules.newId().length,
        lessThanOrEqualTo(BrebSettingsRules.maxIdLength));
  });

  test('igualdad y copyWith', () {
    const a = BrebSettings(llaves: [nequi]);
    expect(a, const BrebSettings(llaves: [nequi]));
    expect(a.hashCode, const BrebSettings(llaves: [nequi]).hashCode);
    expect(a == a.copyWith(notifyAllPayments: true), isFalse);
    expect(a == const BrebSettings(llaves: [bancolombia]), isFalse);
    expect(nequi.copyWith(label: 'Otra').id, 'k1');
    const base = BusinessSettings(timeZone: 'America/Bogota');
    expect(base.breb, BrebSettings.empty);
    expect(base.copyWith(breb: a).breb, a);
    expect(base == base.copyWith(breb: a), isFalse);
    expect(base.copyWith(name: 'X').breb, BrebSettings.empty);
  });
}
