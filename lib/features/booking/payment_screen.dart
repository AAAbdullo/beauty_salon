import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repositories/payments_repository.dart';
import '../../core/data/repository_exception.dart';
import '../../core/models/booking_draft.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/result.dart';
import '../../core/utils/uuid.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import 'booking_widgets.dart';

/// Онлайн-оплата записи (ТЗ M-09): депозит 20% или полная сумма через Click / Payme / Uzum / карту.
class PaymentScreen extends StatefulWidget {
  final BookingDraft draft;
  final VoidCallback onBack;

  /// Платёж прошёл: создать запись. Возвращает `true`, если запись создана.
  final Future<bool> Function(PaymentReceipt receipt) onPaid;

  /// Идёт ли оплата: пока идёт, «Назад» не должна закрывать экран (иначе деньги спишутся без записи)
  final ValueChanged<bool>? onBusyChanged;

  const PaymentScreen({
    super.key,
    required this.draft,
    required this.onBack,
    required this.onPaid,
    this.onBusyChanged,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool _isDeposit = true;
  int _selectedProvider = 0; // 0: Click, 1: Payme, 2: Uzum, 3: Карта
  bool _isProcessing = false;
  String? _error;

  // Ключ идемпотентности попытки оплаты: двойной тап платит один раз
  String _payKey = Uuid.v4();

  // Слот закреплён за клиентом до срока удержания; оплачивать нужно успеть
  Timer? _holdTimer;
  int _secondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _secondsLeft = _remaining();
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    if (_isProcessing) widget.onBusyChanged?.call(false);
    super.dispose();
  }

  void _setBusy(bool busy) {
    setState(() => _isProcessing = busy);
    widget.onBusyChanged?.call(busy);
  }

  int _remaining() => widget.draft.holdExpiresAt.difference(AppClock.now()).inSeconds.clamp(0, 1 << 30);

  void _tick() {
    if (!mounted || _isProcessing) return; // пока идёт оплата, сервер сам продлевает удержание
    final left = _remaining();
    if (left > 0) {
      setState(() => _secondsLeft = left);
      return;
    }
    _holdTimer?.cancel();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Время брони истекло', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(
          'Слот больше не закреплён за вами. Выберите время заново — деньги не списаны.',
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Выбрать время', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ).then((_) {
      if (mounted) widget.onBack();
    });
  }

  String get _timerLabel =>
      '${(_secondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_secondsLeft % 60).toString().padLeft(2, '0')}';

  static final _providers = [
    ('Click', Icons.radio_button_checked, AppColors.onSoft(const Color(0xFF007AFF))),
    ('Payme', Icons.account_balance_wallet, Color(0xFF00C7B5)),
    ('Uzum', Icons.shopping_bag, Color(0xFF7000FF)),
    ('Сохранённая карта ···· 4417', Icons.credit_card, Color(0xFFFF5A00)),
  ];

  int get _amount => _isDeposit ? widget.draft.depositSum : widget.draft.sumPrice;

  Future<void> _pay() async {
    if (_isProcessing) return; // второй тап в том же кадре
    _error = null;
    _setBusy(true);
    final provider = _providers[_selectedProvider].$1;
    final onPaid = widget.onPaid; // экран мог закрыться, пока шла оплата: квитанцию всё равно нужно передать дальше
    try {
      final result = await AppScope.read(context).payments.pay(
        amount: _amount,
        provider: provider,
        holdId: widget.draft.holdId,
        idempotencyKey: _payKey,
      );
      switch (result) {
        case Success(:final value):
          // Платёж прошёл — создаём запись; при отказе платёж вернёт вызывающий код
          await onPaid(value);
          if (mounted) _setBusy(false);
        case Failure(:final error):
          if (!mounted) return;
          _setBusy(false);
          setState(() {
            _error = error.message;
            _payKey = Uuid.v4(); // следующая попытка — новый платёж
          });
      }
    } on RepositoryException catch (e) {
      // Связь оборвалась: ключ сохраняется, повтор не спишет деньги дважды
      if (mounted) {
        _setBusy(false);
        setState(() => _error = e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isProcessing,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        // Как в Aphra: межстрочный интервал плотнее, чем у основного текста темы
        body: DefaultTextStyle.merge(
          style: TextStyle(height: 1.2, color: AppColors.ink),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                BookingHeader(
                  title: 'Оплата',
                  subtitle: widget.draft.salonName,
                  onBack: _isProcessing ? null : widget.onBack,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(AppSizes.screenPadding, 6, AppSizes.screenPadding, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HoldBanner(active: true, timer: _timerLabel, lowTime: _secondsLeft < 120),
                        const SizedBox(height: 12),
                        _buildServiceCostCard(),
                        const SizedBox(height: 16),
                        _buildDepositToggle(),
                        const SizedBox(height: 10),
                        Center(
                          child: Text(
                            _isDeposit
                                ? 'Остаток ${Formatters.formatSum(widget.draft.sumPrice - widget.draft.depositSum)} оплатите в салоне.'
                                : 'Услуга будет полностью оплачена.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                          ),
                        ),
                        const SizedBox(height: 24),
                        const BookingSectionTitle('Способ оплаты'),
                        const SizedBox(height: 12),
                        _buildPaymentMethods(),
                        if (_error != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _error!,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.error),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 16, color: AppColors.muted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Данные карты мы не храним, платёж проходит через провайдера. '
                                'При отмене не позднее чем за 2 часа деньги вернутся полностью.',
                                style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: BookingActionBar(
          child: AppGradientButton(
            text: 'Оплатить ${Formatters.formatSum(_amount)}',
            isLoading: _isProcessing,
            onPressed: _pay,
          ),
        ),
      ),
    );
  }

  /// Что оплачивается: услуга, салон и мастер, время; справа полная стоимость
  Widget _buildServiceCostCard() {
    final d = widget.draft;
    return BookingPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.serviceName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${d.salonName} · ${d.masterName}', style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(Formatters.formatSum(d.sumPrice), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            ],
          ),
          Divider(height: 22, color: AppColors.line),
          Row(
            children: [
              Icon(Icons.calendar_today_outlined, size: 15, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${Formatters.dayLabel(d.dateTime)}, ${Formatters.time(d.dateTime)} · ${d.durationLabel}',
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Депозит или полная сумма — две карточки с радиокнопкой, выбранная с розовой рамкой
  Widget _buildDepositToggle() {
    Widget option(bool deposit, String label) {
      final isSelected = _isDeposit == deposit;
      return Expanded(
        child: SelectableCard(
          selected: isSelected,
          onTap: _isProcessing ? null : () => setState(() => _isDeposit = deposit),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              RadioMark(selected: isSelected),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.primaryText : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        option(true, 'Депозит ${Formatters.formatSum(widget.draft.depositSum)}'),
        const SizedBox(width: 8),
        option(false, 'Полностью'),
      ],
    );
  }

  Widget _buildPaymentMethods() {
    return Column(
      children: List.generate(_providers.length, (index) {
        final (name, icon, color) = _providers[index];
        final isSelected = _selectedProvider == index;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SelectableCard(
            selected: isSelected,
            onTap: _isProcessing ? null : () => setState(() => _selectedProvider = index),
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                RadioMark(selected: isSelected),
                const SizedBox(width: 12),
                Expanded(child: Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, size: 18, color: color),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}
