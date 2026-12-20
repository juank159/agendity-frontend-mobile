import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';

/// Pagos Bre-B recibidos (últimas 24 h) que el servidor no pudo asignar
/// solos, para asignarlos a mano al cobro abierto.
class GetUnassignedBrebPaymentsUseCase
    extends UseCase<List<BrebReceivedPayment>, NoParams> {
  final BrebRepository repository;

  GetUnassignedBrebPaymentsUseCase(this.repository);

  @override
  Future<Either<Failure, List<BrebReceivedPayment>>> call(NoParams params) =>
      repository.getUnassignedPayments();
}
