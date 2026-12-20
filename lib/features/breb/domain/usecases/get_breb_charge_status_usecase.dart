import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';

/// Estado de un cobro abierto (por su id). Se consulta cada
/// `BrebRules.statusPollInterval` mientras se espera el pago; un
/// `NetworkFailure` se ignora (la cuenta atrás hará vencer el cobro).
class GetBrebChargeStatusUseCase extends UseCase<BrebChargeState, String> {
  final BrebRepository repository;

  GetBrebChargeStatusUseCase(this.repository);

  @override
  Future<Either<Failure, BrebChargeState>> call(String params) async {
    final chargeId = params.trim();
    final invalid = BrebRules.checkChargeId(chargeId);
    if (invalid != null) return Left(invalid);
    return repository.getChargeStatus(chargeId);
  }
}
