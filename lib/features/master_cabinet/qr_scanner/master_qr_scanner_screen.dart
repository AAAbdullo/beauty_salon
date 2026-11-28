import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart' hide Text;
import '../../../core/l10n/app_locale.dart';
import '../../../core/l10n/app_text.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../core/utils/clock.dart';
import '../../../core/data/app_scope.dart';
import '../../../core/data/repositories/visit_qr_repository.dart';
import '../../../core/data/repository_exception.dart';
import '../../../core/services/app_state_service.dart' show VisitQrResult;
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatars/avatar_image.dart';
import '../../../core/widgets/buttons/app_gradient_button.dart';

class MasterQrScannerScreen extends StatefulWidget {
  final VoidCallback onBack;

  const MasterQrScannerScreen({super.key, required this.onBack});

  @override
  State<MasterQrScannerScreen> createState() => _MasterQrScannerScreenState();
}

class _MasterQrScannerScreenState extends State<MasterQrScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    // normal, а не noDuplicates: после «Попробовать снова» тот же код (он живёт 60 с) должен проверяться снова.
    // Повторы одного кода подавляет сам экран (см. _onDetect).
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  // Код, визит по которому только что подтверждён: пока он в кадре, повторно не обрабатываем
  String? _consumedRaw;
  DateTime? _consumedAt;
  static const _consumedCooldown = Duration(seconds: 5);

  // Идёт проверка кода на сервере: новые коды в это время игнорируются
  bool _isProcessing = false;
  int _stateView = 0; // 0: Видоискатель, 1: Успех, 2: Ошибка

  String _scannedClientName = '';
  String? _scannedClientAvatar;
  String _scannedServiceName = '';
  String _scannedTime = '';
  String _scannedPaymentMethod = '';
  String _errorMessage = '';

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_stateView != 0 || _isProcessing) return;
    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        final consumedAt = _consumedAt;
        final stillInFrame =
            value == _consumedRaw && consumedAt != null && AppClock.now().difference(consumedAt) < _consumedCooldown;
        if (stillInFrame) continue; // тот же, уже принятый код всё ещё перед камерой
        _processScannedCode(value);
        break;
      }
    }
  }

  /// Проверка QR по правилам ТЗ: формат, 60-секундный срок, одноразовость, салон, окно −30/+60 мин.
  /// Проверку и подтверждение визита делает «сервер» (VisitQrRepository), приложение показывает результат.
  Future<void> _processScannedCode(String rawCode) =>
      _verify(() => AppScope.read(context).visitQr.verifyAndConfirm(rawCode), consumedRaw: rawCode);

  /// Общая часть для камеры и демо: запускает проверку «на сервере» и показывает результат
  Future<void> _verify(Future<VisitQrResult> Function() run, {String? consumedRaw}) async {
    if (_isProcessing) return;
    _isProcessing = true;
    try {
      final result = await run();
      if (!mounted) return;
      final booking = result.booking;
      setState(() {
        if (booking != null) {
          // Имя и фото — из самой записи: на телефоне мастера «клиент приложения» — это он сам
          _scannedClientName = booking.clientName.isNotEmpty ? booking.clientName : 'Клиент';
          _scannedClientAvatar = booking.clientAvatar;
          _scannedServiceName = booking.serviceName;
          _scannedTime = '${booking.date}, ${booking.time}';
          _scannedPaymentMethod = booking.isPaidWithCredits
              ? '${booking.paymentMethod} · ${booking.credits} кр.'
              : booking.paymentMethod;
          _stateView = 1;
        } else {
          _errorMessage = result.error ?? 'Код не распознан.';
          _stateView = 2;
        }
      });
      if (booking != null && consumedRaw != null) {
        _consumedRaw = consumedRaw;
        _consumedAt = AppClock.now();
      }
    } on RepositoryException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _stateView = 2;
      });
    } finally {
      _isProcessing = false;
    }
  }

  /// Демо для симулятора (камеры нет): «клиент» показывает QR ближайшей записи в этот салон.
  /// Работает только с мок-репозиторием ([DemoVisitQr]); у настоящего сервера обхода окна визита нет.
  Future<void> _simulateClientQr() async {
    if (_isProcessing) return;
    final deps = AppScope.read(context);
    final repo = deps.visitQr;
    final demo = repo is DemoVisitQr ? repo as DemoVisitQr : null;
    if (demo == null) return;
    final candidates = deps.appState.activeBookings.where((b) => b.salonId == deps.appState.masterSalonId);
    if (candidates.isEmpty) {
      setState(() {
        _errorMessage = 'Нет активных записей в салон ${deps.appState.masterSalon} для проверки.';
        _stateView = 2;
      });
      return;
    }
    await _verify(() => demo.confirmDemoVisit(candidates.first.id));
  }

  @override
  Widget build(BuildContext context) {
    // Камера (MobileScanner) всегда остаётся в дереве: результат показывается поверх неё.
    // Если удалять виджет камеры и запускать её заново вручную, на iOS stop/start
    // идут одновременно и блокируют главный поток — приложение зависает.
    // Пока открыт результат, новые коды игнорируются в _onDetect.
    return Stack(
      children: [
        _buildScannerView(),
        if (_stateView == 1) Positioned.fill(child: _buildSuccessView()),
        if (_stateView == 2) Positioned.fill(child: _buildErrorView()),
      ],
    );
  }

  /// Круглая белая кнопка (как в Aphra)
  Widget _roundButton({required Widget icon, required VoidCallback onTap, String? tooltip}) {
    final button = Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      elevation: 1.5,
      shadowColor: const Color(0x332B1430),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(dimension: 40, child: Center(child: icon)),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tr(tooltip), child: button);
  }

  Widget _buildScannerView() {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
                child: Row(
                  children: [
                    _roundButton(
                      icon: Icon(Icons.arrow_back_rounded, color: AppColors.ink, size: 21),
                      onTap: widget.onBack,
                    ),
                    const Expanded(
                      child: Text(
                        'Сканирование QR',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                    // Состояние фонарика читаем у самой камеры: оно не расходится с ней после смены камеры
                    ValueListenableBuilder<MobileScannerState>(
                      valueListenable: _scannerController,
                      builder: (context, state, _) {
                        final isOn = state.torchState == TorchState.on;
                        return _roundButton(
                          icon: Icon(
                            isOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                            color: isOn ? AppColors.gold : AppColors.ink,
                            size: 21,
                          ),
                          tooltip: 'Фонарик',
                          onTap: () async {
                            try {
                              await _scannerController.toggleTorch();
                            } catch (_) {
                              // Фонарика нет (симулятор / фронтальная камера) — просто игнорируем
                            }
                          },
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _roundButton(
                      icon: const Icon(Icons.flip_camera_ios_outlined, color: AppColors.primary, size: 21),
                      tooltip: 'Сменить камеру',
                      onTap: () async {
                        try {
                          await _scannerController.switchCamera();
                        } catch (_) {
                          // Камера недоступна (симулятор) — переключать нечего
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Отсканируйте живой QR-код клиента для подтверждения визита',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.35),
              ),
              const Spacer(),
              // Реальная камера видоискателя сканера
              Center(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.primary, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(21),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(
                          controller: _scannerController,
                          onDetect: _onDetect,
                          errorBuilder: (context, error) {
                            return Container(
                              color: Colors.black87,
                              padding: const EdgeInsets.all(16),
                              child: const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 40),
                                    SizedBox(height: 8),
                                    Text(
                                      'Камера недоступна (симулятор)\nВоспользуйтесь кнопками теста ниже',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.white70, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // Уголки видоискателя
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1),
                              borderRadius: BorderRadius.circular(21),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFE9EE),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 18, color: AppColors.primaryText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Код обновляется каждые 60 секунд, скриншот не подойдёт.',
                        style: TextStyle(fontSize: 12, color: AppColors.ink, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              // Кнопки симуляции — только в отладочной сборке: в релизе мастер не должен подтверждать визиты без клиента
              if (kDebugMode && AppScope.read(context).visitQr is DemoVisitQr) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _simulateClientQr,
                        style: _demoButtonStyle,
                        child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Демо: QR клиента')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _processScannedCode('GZL|unknown|${DateTime.now().millisecondsSinceEpoch}|demo'),
                        style: _demoButtonStyle,
                        child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Демо: чужой код')),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// Отладочные кнопки сканера — контурные «таблетки» в одну строку
  ButtonStyle get _demoButtonStyle => OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(44),
    foregroundColor: AppColors.primaryText,
    side: BorderSide(color: AppColors.isDark ? AppColors.primary : const Color(0xFFFF83C5)),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );

  Widget _buildSuccessView() {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Container(
        color: AppColors.canvas,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSizes.screenPadding),
            child: Column(
              children: [
                const Spacer(),
                const _SuccessBadge(),
                const SizedBox(height: 20),
                Text(
                  'Визит подтверждён',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 4))],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Клиент', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                          Row(
                            children: [
                              ClipOval(
                                child: _scannedClientAvatar == null
                                    ? const SizedBox(width: 24, height: 24, child: Icon(Icons.person, size: 18))
                                    : Image(
                                        image: avatarProvider(_scannedClientAvatar!),
                                        width: 24,
                                        height: 24,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => const Icon(Icons.person, size: 18),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _scannedClientName,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Divider(height: 20, color: AppColors.line),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Услуга', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _scannedServiceName,
                              textAlign: TextAlign.end,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      Divider(height: 20, color: AppColors.line),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Запись', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _scannedTime,
                              textAlign: TextAlign.end,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      Divider(height: 20, color: AppColors.line),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Оплата', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _scannedPaymentMethod,
                              textAlign: TextAlign.end,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Салону начислена оплата. Клиенту отправлен запрос на отзыв.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const Spacer(),
                AppGradientButton(
                  text: 'Готово',
                  onPressed: () {
                    setState(() => _stateView = 0);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Container(
        color: AppColors.canvas,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSizes.screenPadding),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(color: AppColors.soft(const Color(0xFFFFE5EC)), shape: BoxShape.circle),
                  child: Icon(Icons.close_rounded, size: 46, color: AppColors.onSoft(AppColors.error)),
                ),
                const SizedBox(height: 20),
                Text(
                  'Код не подошёл',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 4))],
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: AppColors.onSoft(AppColors.error)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage,
                          style: TextStyle(fontSize: 12, color: AppColors.ink, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                AppGradientButton(
                  text: 'Попробовать снова',
                  onPressed: () {
                    setState(() => _stateView = 0);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Галочка в мягком розовом круге с конфетти вокруг (как на экране успешной записи Aphra)
class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  static Widget _stroke(double angle) => Transform.rotate(
    angle: angle,
    child: Container(
      width: 11,
      height: 3.5,
      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2)),
    ),
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 110,
    height: 110,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFAD0E6),
          ),
          child: const Icon(Icons.check_rounded, color: AppColors.primary, size: 44),
        ),
        Positioned(left: 6, top: 16, child: _stroke(0.8)),
        Positioned(right: 10, top: 6, child: _stroke(-1.0)),
        Positioned(left: 4, bottom: 14, child: _stroke(-0.6)),
        Positioned(right: 6, bottom: 22, child: _stroke(0.6)),
      ],
    ),
  );
}
