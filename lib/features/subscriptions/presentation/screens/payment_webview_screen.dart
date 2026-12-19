import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/routes/routes.dart';
import 'package:login_signup/core/widgets/empty_state.dart';
import 'package:login_signup/core/widgets/error_state.dart';
import 'package:login_signup/core/widgets/loading_state.dart';
import 'package:login_signup/shared/utils/external_link.dart';
import 'package:login_signup/shared/widgets/app_dialogs.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../controllers/subscription_controller.dart';
import '../widgets/payment_verification_view.dart';

/// Checkout de Wompi. Al detectar la redirección de vuelta verifica el pago
/// en el backend (`SubscriptionController.verifyPayment`): la URL nunca
/// decide si el pago fue exitoso (ni `id=`, ni los errores `net::ERR`).
///
/// `myapp://payment-demo…` (solo con `NODE_ENV=development` en el backend)
/// no abre la webview: pregunta si simular el pago y lo verifica igual,
/// contra el backend.
///
/// En la web (PWA) no hay webview: el checkout se abre en otra pestaña y, al
/// volver, "Ya pagué" verifica el pago en el backend igual que el callback.
class PaymentWebViewScreen extends StatefulWidget {
  const PaymentWebViewScreen({super.key});

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  final SubscriptionController controller = Get.find<SubscriptionController>();

  late final String _url;
  WebViewController? _webViewController;
  int _progress = 0;
  String? _loadError;
  bool _callbackHandled = false;

  bool get _isDemoUrl => _url.startsWith('myapp://');

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    _url = args is Map ? (args['url'] as String? ?? '') : '';
    controller.resetVerification();

    if (_url.isEmpty) return;

    if (_isDemoUrl) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _askDemoPayment();
      });
      return;
    }

    if (kIsWeb) {
      _openCheckoutTab();
      return;
    }

    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (url) {
            // Algunas plataformas no pasan los 302 por onNavigationRequest.
            if (isPaymentCallbackUrl(url)) _onCallbackDetected();
          },
          onNavigationRequest: (request) {
            if (isPaymentCallbackUrl(request.url)) {
              _onCallbackDetected();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            // Un error de carga NO significa pago exitoso.
            if (error.isForMainFrame == true && !_callbackHandled && mounted) {
              setState(() => _loadError = error.description);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_url));
  }

  void _openCheckoutTab() => openExternalLink(Uri.parse(_url));

  void _onCallbackDetected() {
    if (_callbackHandled) return;
    _callbackHandled = true;
    _verify();
  }

  Future<void> _verify() async {
    final result = await controller.verifyPayment();
    if (result == PaymentVerificationStatus.approved && mounted) {
      Get.offAllNamed(GetRoutes.paymentSuccess,
          arguments: controller.verifiedSubscription);
    }
  }

  void _backToPlans() => Navigator.of(context).maybePop();

  void _goHome() => Get.offAllNamed(GetRoutes.home);

  void _reloadCheckout() {
    setState(() => _loadError = null);
    _webViewController?.loadRequest(Uri.parse(_url));
  }

  Future<void> _askDemoPayment() async {
    final reference = Uri.tryParse(_url)?.queryParameters['reference'] ?? '';
    final approve = await AppDialogs.confirm(
      title: 'Pago de prueba',
      message: 'Simulación de pago para desarrollo. El backend lo verifica '
          'igual que un pago real.'
          '${reference.isEmpty ? '' : '\nReferencia: $reference'}',
      confirmLabel: 'Simular pago aprobado',
      cancelLabel: 'Cancelar',
      icon: Icons.science_rounded,
    );
    if (!mounted) return;
    if (approve) {
      _onCallbackDetected();
    } else {
      _backToPlans();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pagar suscripción'),
        actions: [
          IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Cerrar',
            onPressed: _backToPlans,
          ),
        ],
      ),
      body: _url.isEmpty
          ? ErrorState(
              title: 'Enlace de pago no válido',
              message: 'No se recibió un enlace de pago.',
              actionLabel: 'Volver',
              actionIcon: Icons.arrow_back_rounded,
              onRetry: _backToPlans,
            )
          : Obx(() {
              if (controller.verification.value !=
                  PaymentVerificationStatus.idle) {
                return PaymentVerificationView(
                  onBackToPlans: _backToPlans,
                  onGoHome: _goHome,
                  onVerify: _verify,
                );
              }
              if (_isDemoUrl) {
                return const LoadingState(
                    message: 'Abriendo pago de prueba…', skeleton: false);
              }
              if (_loadError != null) {
                return ErrorState(
                  title: 'No se pudo cargar la página de pago',
                  message: _loadError!,
                  onRetry: _reloadCheckout,
                );
              }
              if (kIsWeb) {
                return Column(
                  children: [
                    const _SecureStrip(),
                    Expanded(
                      child: EmptyState(
                        icon: Icons.open_in_new_rounded,
                        message: 'El pago se abrió en otra pestaña',
                        subMessage: 'Cuando termines de pagar en Wompi, '
                            'vuelve aquí y toca "Ya pagué".',
                        actionLabel: 'Ya pagué',
                        actionIcon: Icons.verified_rounded,
                        onAction: _verify,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openCheckoutTab,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Abrir de nuevo la página de pago'),
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              }
              return Column(
                children: [
                  const _SecureStrip(),
                  if (_progress < 100)
                    LinearProgressIndicator(
                        value: _progress / 100, minHeight: 3),
                  Expanded(
                    child: WebViewWidget(controller: _webViewController!),
                  ),
                ],
              );
            }),
    );
  }
}

/// La redirección de vuelta es `myapp://payment-callback` o, cuando el
/// backend la reemplaza para Wompi, una URL http(s) con ruta `/payment-callback`.
bool isPaymentCallbackUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  if (uri.scheme == 'myapp') return uri.host == 'payment-callback';
  return uri.path.contains('/payment-callback');
}

/// Franja bajo la barra del checkout: el pago lo procesa Wompi y la app
/// solo verifica el resultado con el backend.
class _SecureStrip extends StatelessWidget {
  const _SecureStrip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = context.tokens.success;
    return Container(
      width: double.infinity,
      color: tone.container,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.lock_rounded, size: 16, color: tone.onContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              kIsWeb
                  ? 'Pago seguro con Wompi, en otra pestaña.'
                  : 'Pago seguro con Wompi. Al terminar volverás a la app.',
              style: theme.textTheme.bodySmall?.copyWith(
                  color: tone.onContainer, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
