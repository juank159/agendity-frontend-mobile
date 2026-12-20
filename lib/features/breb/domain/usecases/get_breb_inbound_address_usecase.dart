import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';

/// Dirección de correo del negocio para reenviar los avisos del banco.
/// Servidor sin Bre-B configurado: `BrebNotConfiguredFailure`.
class GetBrebInboundAddressUseCase
    extends UseCase<BrebInboundAddress, NoParams> {
  final BrebRepository repository;

  GetBrebInboundAddressUseCase(this.repository);

  @override
  Future<Either<Failure, BrebInboundAddress>> call(NoParams params) =>
      repository.getInboundAddress();
}
