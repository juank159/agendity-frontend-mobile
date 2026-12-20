import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';

class CreateBrebChargeParams {
  final String appointmentId;

  /// Lo que se quiere cobrar: > 0 y sin superar el saldo de la cita.
  final double amount;

  const CreateBrebChargeParams({
    required this.appointmentId,
    required this.amount,
  });
}

/// Abre un cobro Bre-B para una cita (solo Owner, con conexión). Devuelve las
/// llaves del negocio (con su QR si lo tienen), el monto exacto a transferir
/// y cuándo vence. Sin red: `BrebNeedsInternetFailure`.
class CreateBrebChargeUseCase
    extends UseCase<BrebCharge, CreateBrebChargeParams> {
  final BrebRepository repository;

  CreateBrebChargeUseCase(this.repository);

  @override
  Future<Either<Failure, BrebCharge>> call(
      CreateBrebChargeParams params) async {
    final appointmentId = params.appointmentId.trim();
    final invalid = BrebRules.checkId(appointmentId, 'la cita a cobrar') ??
        BrebRules.checkAmount(params.amount);
    if (invalid != null) return Left(invalid);
    return repository.createCharge(
        appointmentId: appointmentId, amount: params.amount);
  }
}
