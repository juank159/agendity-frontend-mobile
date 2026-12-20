import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/settings/domain/entities/business_settings.dart';
import 'package:login_signup/features/settings/domain/repositories/settings_repository.dart';
import 'package:login_signup/features/settings/domain/usecases/breb_settings_rules.dart';

/// Guarda las llaves Bre-B y "que suene todo pago" (solo Owner, con
/// conexión). La lista enviada sustituye a la guardada; las filas sin llave
/// no se guardan y una llave sin nombre se llama "Llave" (como en Menú Plat).
class UpdateBrebSettingsUseCase extends UseCase<BusinessSettings, BrebSettings> {
  final SettingsRepository repository;

  UpdateBrebSettingsUseCase(this.repository);

  @override
  Future<Either<Failure, BusinessSettings>> call(BrebSettings params) async {
    final settings = BrebSettingsRules.normalize(params);
    final invalid = BrebSettingsRules.check(settings);
    if (invalid != null) return Left(invalid);
    return repository.updateBreb(settings);
  }
}
