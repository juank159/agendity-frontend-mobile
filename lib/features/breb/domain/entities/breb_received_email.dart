/// Por qué un correo del banco no se concilió solo (`reason` de
/// `breb_unmatched_emails`, backend `BrebUnmatchedReason`).
enum BrebEmailReason {
  unknownSlug('unknown_slug'),
  notApproved('not_approved'),
  notASale('not_a_sale'),
  parseError('parse_error'),
  statusRejected('status_rejected'),
  noPendingMatch('no_pending_match'),
  multipleMatches('multiple_matches'),
  registrationFailed('registration_failed'),
  alreadyClaimed('already_claimed');

  final String apiValue;
  const BrebEmailReason(this.apiValue);

  /// `null` si el servidor manda un motivo que esta versión no conoce.
  static BrebEmailReason? fromApi(Object? value) {
    final text = value?.toString().trim().toLowerCase();
    for (final reason in values) {
      if (reason.apiValue == text) return reason;
    }
    return null;
  }

  /// La plata SÍ llegó: se puede asignar a mano a un cobro
  /// (`BREB_ASSIGNABLE_REASONS` del backend).
  bool get isAssignable =>
      this == noPendingMatch ||
      this == multipleMatches ||
      this == registrationFailed ||
      this == alreadyClaimed;
}

/// Un correo recibido en la dirección Bre-B del negocio que no se concilió
/// solo (`GET /payments/breb/recent-emails`, los últimos 20). Diagnóstico:
/// sirve para ver por qué un pago no se marcó solo y para abrir el enlace de
/// confirmación del reenvío de Gmail.
class BrebReceivedEmail {
  /// Marca con la que el servidor añade al final del correo un dato técnico
  /// (por qué sonó o no): `UNMATCHED_DIAG_MARK` del backend.
  static const diagnosticMark = '[DIAGNÓSTICO]';

  final String id;

  /// Motivo conocido, o `null` si es uno nuevo (ver [rawReason]).
  final BrebEmailReason? reason;

  /// El motivo tal como lo mandó el servidor.
  final String rawReason;
  final double? amount;
  final String? reference;
  final String? payerName;
  final String? bankLabel;

  /// Llave a la que llegó el pago, si el correo la dice.
  final String? llave;

  /// Texto completo guardado: el correo y, tras [diagnosticMark], el dato
  /// técnico del servidor. Para mostrar, [body] y [diagnostic].
  final String rawBody;

  /// Cobro al que se asignó a mano; `null` = sin asignar.
  final String? resolvedChargeId;

  /// Cuándo llegó, en hora del negocio.
  final DateTime? createdAt;

  const BrebReceivedEmail({
    required this.id,
    required this.rawReason,
    this.reason,
    this.amount,
    this.reference,
    this.payerName,
    this.bankLabel,
    this.llave,
    this.rawBody = '',
    this.resolvedChargeId,
    this.createdAt,
  });

  int get _diagnosticAt => rawBody.lastIndexOf(diagnosticMark);

  /// El correo, sin el dato técnico del servidor.
  String get body => _diagnosticAt >= 0
      ? rawBody.substring(0, _diagnosticAt).trimRight()
      : rawBody;

  /// El dato técnico del servidor (vacío si no hay).
  String get diagnostic => _diagnosticAt >= 0
      ? rawBody.substring(_diagnosticAt + diagnosticMark.length).trim()
      : '';

  /// El servidor no pudo verificar que el correo venga del banco.
  bool get isUnverified => diagnostic.contains('SIN VERIFICAR');

  bool get isResolved => resolvedChargeId != null;

  static final _url = RegExp(r'https?://[^\s<>"\)]+');
  static final _trailingPunctuation = RegExp(r'[.,;]+$');

  /// Enlaces del correo, sin repetir (p. ej. el de confirmar el reenvío de
  /// Gmail).
  List<String> get links => _url
      .allMatches(body)
      .map((match) => match.group(0)!.replaceAll(_trailingPunctuation, ''))
      .toSet()
      .toList();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebReceivedEmail &&
          other.id == id &&
          other.rawReason == rawReason &&
          other.amount == amount &&
          other.reference == reference &&
          other.payerName == payerName &&
          other.bankLabel == bankLabel &&
          other.llave == llave &&
          other.rawBody == rawBody &&
          other.resolvedChargeId == resolvedChargeId &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, rawReason, amount, reference, payerName,
      bankLabel, llave, rawBody, resolvedChargeId, createdAt);

  @override
  String toString() => 'BrebReceivedEmail($id, $rawReason, $amount)';
}
