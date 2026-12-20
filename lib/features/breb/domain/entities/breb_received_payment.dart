/// Un pago Bre-B que SÍ llegó al banco pero el servidor no pudo asignar solo
/// a un cobro (el cliente transfirió otro valor, llegó tarde, dos
/// transferencias iguales al mismo tiempo…). Quien cobra lo asigna a mano
/// (`GET /payments/breb/unassigned`, últimas 24 h).
class BrebReceivedPayment {
  final String id;
  final double amount;
  final String? payerName;
  final String? bankLabel;

  /// Referencia de la transferencia según el banco.
  final String? reference;

  /// Cuándo llegó, en hora del negocio (`DateCodec`).
  final DateTime? receivedAt;

  const BrebReceivedPayment({
    required this.id,
    required this.amount,
    this.payerName,
    this.bankLabel,
    this.reference,
    this.receivedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebReceivedPayment &&
          other.id == id &&
          other.amount == amount &&
          other.payerName == payerName &&
          other.bankLabel == bankLabel &&
          other.reference == reference &&
          other.receivedAt == receivedAt;

  @override
  int get hashCode =>
      Object.hash(id, amount, payerName, bankLabel, reference, receivedAt);

  @override
  String toString() => 'BrebReceivedPayment($id, $amount, $payerName)';
}
