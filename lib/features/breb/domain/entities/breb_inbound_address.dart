/// Dirección de correo exclusiva del negocio a la que se reenvían los avisos
/// del banco (`GET /payments/breb/inbound-address`): `pagos-ag<código>@…`.
class BrebInboundAddress {
  final String email;
  final String slug;

  const BrebInboundAddress({required this.email, required this.slug});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebInboundAddress &&
          other.email == email &&
          other.slug == slug;

  @override
  int get hashCode => Object.hash(email, slug);

  @override
  String toString() => 'BrebInboundAddress($email)';
}
