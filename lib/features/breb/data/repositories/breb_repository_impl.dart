import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/network/safe_call.dart';
import 'package:login_signup/features/breb/data/datasources/breb_remote_datasource.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';
import 'package:login_signup/features/breb/domain/failures/breb_failures.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';

/// Bre-B solo con conexión (D.11c): sin base local ni bandeja. Cuando un
/// cobro queda pagado (la consulta de estado dice `matched`, o se asignó un
/// pago a mano) llama a [onPaid] una vez por cobro: la DI lo conecta con la
/// sincronización, que trae la cita ya pagada y su pago.
class BrebRepositoryImpl implements BrebRepository {
  final BrebRemoteDataSource _remote;
  final void Function()? _onPaid;
  final Set<String> _paidCharges = {};

  BrebRepositoryImpl(this._remote, {void Function()? onPaid})
      : _onPaid = onPaid;

  @override
  Future<Either<Failure, BrebCharge>> createCharge({
    required String appointmentId,
    required double amount,
  }) =>
      safeCall(() => _remote.createCharge(appointmentId, amount),
          refine: _refineCharge);

  @override
  Future<Either<Failure, BrebChargeState>> getChargeStatus(String chargeId) =>
      safeCall(() async {
        final state = await _remote.getChargeStatus(chargeId);
        if (state.status.isPaid) _notifyPaid(chargeId);
        return state;
      }, refine: refineBrebFailure);

  @override
  Future<Either<Failure, Unit>> cancelCharge(String chargeId) =>
      safeCall(() async {
        await _remote.cancelCharge(chargeId);
        return unit;
      }, refine: refineBrebFailure);

  @override
  Future<Either<Failure, List<BrebReceivedPayment>>> getUnassignedPayments() =>
      safeCall(_remote.getUnassignedPayments, refine: refineBrebFailure);

  @override
  Future<Either<Failure, Unit>> assignPayment({
    required String chargeId,
    required String paymentId,
  }) =>
      safeCall(() async {
        await _remote.assignPayment(chargeId, paymentId);
        _notifyPaid(chargeId);
        return unit;
      }, refine: refineBrebFailure);

  @override
  Future<Either<Failure, String>> previewQr({
    required String template,
    required double amount,
  }) =>
      safeCall(() => _remote.previewQr(template, amount),
          refine: refineBrebFailure);

  @override
  Future<Either<Failure, BrebInboundAddress>> getInboundAddress() =>
      safeCall(_remote.getInboundAddress, refine: refineBrebFailure);

  @override
  Future<Either<Failure, List<BrebReceivedEmail>>> getRecentEmails() =>
      safeCall(_remote.getRecentEmails, refine: refineBrebFailure);

  /// Abrir un cobro sin red no es un error técnico: Bre-B no existe sin
  /// conexión y hay que cobrar con otro método.
  static Failure _refineCharge(Failure failure) => failure is NetworkFailure
      ? const BrebNeedsInternetFailure()
      : refineBrebFailure(failure);

  void _notifyPaid(String chargeId) {
    if (_paidCharges.add(chargeId)) _onPaid?.call();
  }
}
