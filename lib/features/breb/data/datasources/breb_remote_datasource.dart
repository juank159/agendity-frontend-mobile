import 'package:dio/dio.dart';
import 'package:login_signup/features/breb/data/models/breb_models.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';

/// `/payments/breb/*` (solo Owner) sobre el Dio `api`. Sin try/catch: los
/// errores los traduce `safeCall`.
abstract class BrebRemoteDataSource {
  Future<BrebCharge> createCharge(String appointmentId, double amount);
  Future<BrebChargeState> getChargeStatus(String chargeId);
  Future<void> cancelCharge(String chargeId);
  Future<List<BrebReceivedPayment>> getUnassignedPayments();
  Future<void> assignPayment(String chargeId, String paymentId);
  Future<String> previewQr(String template, double amount);
  Future<BrebInboundAddress> getInboundAddress();
  Future<List<BrebReceivedEmail>> getRecentEmails();
}

class BrebRemoteDataSourceImpl implements BrebRemoteDataSource {
  static const _base = '/payments/breb';

  final Dio _dio;

  BrebRemoteDataSourceImpl(this._dio);

  @override
  Future<BrebCharge> createCharge(String appointmentId, double amount) async {
    final response = await _dio.post<Map<String, dynamic>>('$_base/charge',
        data: {'appointmentId': appointmentId, 'amount': amount});
    return BrebChargeModel.fromJson(response.data, requested: amount);
  }

  @override
  Future<BrebChargeState> getChargeStatus(String chargeId) async =>
      BrebChargeStateModel.fromJson(
          (await _dio.get<Map<String, dynamic>>('$_base/status/$chargeId'))
              .data);

  @override
  Future<void> cancelCharge(String chargeId) =>
      _dio.post<void>('$_base/cancel/$chargeId');

  @override
  Future<List<BrebReceivedPayment>> getUnassignedPayments() async =>
      BrebReceivedPaymentModel.listFromJson(
          (await _dio.get<List<dynamic>>('$_base/unassigned')).data);

  @override
  Future<void> assignPayment(String chargeId, String paymentId) =>
      _dio.post<void>('$_base/assign',
          data: {'chargeId': chargeId, 'emailId': paymentId});

  @override
  Future<String> previewQr(String template, double amount) async {
    final response = await _dio.post<Map<String, dynamic>>('$_base/qr-preview',
        data: {'template': template, 'amount': amount});
    final payload = response.data?['payload'];
    if (payload is! String || payload.isEmpty) {
      throw const FormatException('El servidor no devolvió un QR');
    }
    return payload;
  }

  @override
  Future<BrebInboundAddress> getInboundAddress() async =>
      BrebInboundAddressModel.fromJson(
          (await _dio.get<Map<String, dynamic>>('$_base/inbound-address'))
              .data);

  @override
  Future<List<BrebReceivedEmail>> getRecentEmails() async =>
      BrebReceivedEmailModel.listFromJson(
          (await _dio.get<List<dynamic>>('$_base/recent-emails')).data);
}
