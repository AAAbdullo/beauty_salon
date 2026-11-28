import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repositories/payments_repository.dart';
import '../../core/data/repository_exception.dart';
import '../../core/models/booking_error.dart';
import '../../core/models/credit_package.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/result.dart';
import '../../core/utils/uuid.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/sheets/app_sheet.dart';

class CreditsScreen extends StatefulWidget {
  /// «Назад» (например, в профиль). Если не задан, кнопки нет: экран открыт из нижней панели
  final VoidCallback? onBack;

  const CreditsScreen({super.key, this.onBack});

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  late final _appState = AppScope.read(context).appState;

  // Пакеты приходят из репозитория (каталог на сервере), а не зашиты в экран
  List<CreditPackage>? _packages;
  bool _packagesFailed = false;

  @override
  void initState() {
    super.initState();
    _appState.addListener(_onStateChanged);
    unawaited(_loadPackages());
  }

  Future<void> _loadPackages() async {
    setState(() => _packagesFailed = false);
    try {
      final packages = await AppScope.read(context).subscription.packages();
      if (mounted) setState(() => _packages = packages);
    } on RepositoryException {
      if (mounted) setState(() => _packagesFailed = true);
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    super.dispose();
  }

  /// K-08: заморозка 7–30 дней, 1 раз в 3 месяца; срок действия сдвигается
  /// Выполнить операцию с абонементом и показать результат; сбой сети и отказ объясняются пользователю
  Future<void> _runSubscriptionAction(
    Future<Result<void, BookingError>> Function() action, {
    required String Function() successMessage,
  }) async {
    try {
      final result = await action();
      if (!mounted) return;
      switch (result) {
        case Success():
          showAppSnack(context, successMessage(), success: true);
        case Failure(:final error):
          showAppSnack(context, error.message);
      }
    } on RepositoryException catch (e) {
      if (mounted) showAppSnack(context, e.message);
    }
  }

  void _showFreezeDialog() {
    // Ключ идемпотентности привязан к открытому окну: двойной тап выполнит операцию один раз
    final requestKey = Uuid.v4();
    var submitting = false;
    if (_appState.isFrozen) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Разморозить абонемент?'),
          content: Text(
            'Абонемент заморожен до ${Formatters.fullDate(_appState.frozenUntil ?? DateTime.now())}. '
            'Неиспользованные дни заморозки не добавятся к сроку действия.',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Отмена', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                if (submitting) return;
                submitting = true;
                Navigator.pop(ctx);
                _runSubscriptionAction(
                  () => AppScope.read(context).subscription.unfreeze(idempotencyKey: requestKey),
                  successMessage: () => 'Абонемент снова активен',
                );
              },
              child: const Text('Разморозить', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      return;
    }

    final blockReason = _appState.freezeBlockReason;
    if (blockReason != null) {
      showAppSnack(context, blockReason);
      return;
    }

    int days = 14;
    showAppSheet<void>(
      context: context,
      title: 'Заморозить абонемент',
      subtitle:
          'От 7 до 30 дней, не чаще 1 раза в 3 месяца. На время заморозки срок действия кредитов останавливается.',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [7, 14, 21, 30].map((d) {
                  final selected = days == d;
                  return ChoiceChip(
                    label: Text('$d дн.'),
                    selected: selected,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(color: selected ? Colors.white : AppColors.ink, fontWeight: FontWeight.w700),
                    onSelected: (_) => setSheet(() => days = d),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                'Новый срок действия: ${Formatters.fullDate(_appState.subscriptionExpiresAt.add(Duration(days: days)))}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryText),
              ),
              const SizedBox(height: 16),
              AppGradientButton(
                text: 'Заморозить на $days дн.',
                onPressed: () {
                  if (submitting) return;
                  submitting = true;
                  Navigator.pop(ctx);
                  _runSubscriptionAction(
                    () => AppScope.read(context).subscription.freeze(days: days, idempotencyKey: requestKey),
                    successMessage: () => 'Абонемент заморожен на $days дн.',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Способы онлайн-оплаты пакета (как на экране оплаты записи)
  static const _providers = ['Click', 'Payme', 'Uzum', 'Сохранённая карта ···· 4417'];

  void _buyPackage(CreditPackage pkg) {
    final name = pkg.name;
    final credits = pkg.credits;
    // Ключи привязаны к открытому окну покупки: двойной тап не спишет деньги и не начислит кредиты дважды
    final payKey = Uuid.v4();
    final purchaseKey = Uuid.v4();
    var provider = _providers.first;
    PaymentReceipt? receipt; // деньги списаны, пакет ещё не выдан
    var purchased = false;
    final isCurrent = name == _appState.subscriptionPlan;
    final preview = _appState.previewPurchase(credits);
    final carryNote = _appState.clientCredits == 0
        ? 'Остатка нет — будет начислено $credits кр.'
        : preview.burned > 0
        ? 'Из текущих ${_appState.clientCredits} кр. перенесётся ${preview.carried} кр. (не больше 20% прежнего пакета), '
              '${preview.burned} кр. сгорят.'
        : 'Текущие ${_appState.clientCredits} кр. сохранятся.';
    final deps = AppScope.read(context);

    Future<void> payAndActivate(BuildContext sheetContext) async {
      try {
        if (receipt == null) {
          final paid = await deps.payments.pay(amount: pkg.price, provider: provider, idempotencyKey: payKey);
          if (!mounted) return;
          switch (paid) {
            case Success(:final value):
              receipt = value;
            case Failure(:final error):
              showAppSnack(context, error.message);
              return;
          }
        }
        final result = await deps.subscription.purchasePackage(
          planName: name,
          paymentReceiptId: receipt!.id,
          idempotencyKey: purchaseKey,
        );
        if (!mounted) return;
        switch (result) {
          case Success():
            purchased = true;
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            showAppSnack(context, 'Пакет «$name» активирован! На балансе ${_appState.clientCredits} кр.', success: true);
          case Failure(:final error):
            // Пакет не выдан — возвращаем деньги, окно закрывается
            unawaited(deps.payments.refund(receiptId: receipt!.id, idempotencyKey: 'refund-$purchaseKey'));
            receipt = null;
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            showAppSnack(context, '${error.message} Платёж будет возвращён.');
        }
      } on RepositoryException catch (e) {
        // Связь оборвалась: если деньги уже списаны, повторное нажатие не платит второй раз
        if (mounted) showAppSnack(context, e.message);
      }
    }

    showAppSheet<void>(
      context: context,
      title: isCurrent ? 'Продлить «$name»' : 'Перейти на «$name»',
      subtitle: '+$credits кредитов на 30 дней. $carryNote Итого на балансе: ${preview.total} кр.',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Способ оплаты', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final p in _providers)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(p),
                  leading: Icon(
                    p == provider ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: AppColors.primary,
                  ),
                  // После списания способ уже не сменить: деньги ушли через выбранный
                  onTap: receipt != null ? null : () => setSheetState(() => provider = p),
                ),
              const SizedBox(height: 8),
              AppGradientButton(
                text: 'Оплатить ${Formatters.formatSum(pkg.price)}',
                onPressed: () => payAndActivate(ctx),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      // Окно закрыли после списания, но без выдачи пакета: деньги возвращаются
      final stuck = receipt;
      if (stuck != null && !purchased) {
        unawaited(deps.payments.refund(receiptId: stuck.id, idempotencyKey: 'refund-$purchaseKey'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      backgroundColor: AppColors.isDark ? AppColors.canvas : Colors.transparent,
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                _buildHeader(),
                const SizedBox(height: 14),
                Padding(padding: const EdgeInsets.symmetric(horizontal: _side), child: _buildBalanceCard()),
                const SizedBox(height: 12),
                Padding(padding: const EdgeInsets.symmetric(horizontal: _side), child: _buildPlanCard()),
                const SizedBox(height: 25),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text('Пакеты кредитов', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'Кредиты действуют во всех салонах-партнерах Go\'zallik',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(padding: const EdgeInsets.symmetric(horizontal: _side), child: _buildPackages()),
              ],
            ),
          ),
        ),
      ),
    );
    if (AppColors.isDark) return page;
    // Цветочный фон Aphra — снаружи Scaffold, чтобы клавиатура его не сжимала
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFFFCEFF4),
        image: DecorationImage(
          image: AssetImage('assets/images/bonuses/background.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
      child: page,
    );
  }

  static const _side = 17.0;

  /// «Стеклянная» карточка Aphra: полупрозрачная белая с белой рамкой и розовой тенью
  BoxDecoration get _glass => BoxDecoration(
    color: AppColors.isDark ? AppColors.surface : const Color(0xC7FFFFFF),
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: AppColors.isDark ? AppColors.line : Colors.white, width: 1.2),
    boxShadow: AppColors.isDark
        ? null
        : const [BoxShadow(color: Color(0x1AB2416F), blurRadius: 18, offset: Offset(0, 6))],
  );

  /// Заголовок по центру; слева стрелка «назад», если экран открыт не из нижней панели
  Widget _buildHeader() {
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.onBack != null)
            Positioned(
              left: 12,
              child: IconButton(
                onPressed: widget.onBack,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.ink, size: 22),
              ),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 64),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Кредиты и Абонемент', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  /// Баланс кредитов — карточка Aphra с розовым фоном-картинкой и подарком в белом круге
  Widget _buildBalanceCard() {
    return Container(
      constraints: const BoxConstraints(minHeight: 112),
      padding: const EdgeInsets.fromLTRB(23, 14, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.isDark ? AppColors.line : const Color(0xCCFFFFFF), width: 1.2),
        gradient: AppColors.isDark ? AppGradients.promo : null,
        image: AppColors.isDark
            ? null
            : const DecorationImage(image: AssetImage('assets/images/bonuses/points_card.jpg'), fit: BoxFit.cover),
        boxShadow: AppColors.isDark
            ? null
            : const [BoxShadow(color: Color(0x29D2669E), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Container(
            width: 61,
            height: 61,
            decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
            child: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.primary, size: 27),
          ),
          const SizedBox(width: 19),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_appState.clientCredits} кр.',
                    style: const TextStyle(fontSize: 35, fontWeight: FontWeight.w800, height: 1.1),
                  ),
                ),
                const SizedBox(height: 4),
                Text('Доступно кредитов', style: TextStyle(color: AppColors.muted, fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Тариф: название, заморозка, прогресс использования и срок действия
  Widget _buildPlanCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(19, 16, 16, 16),
      decoration: _glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Color(0xFFFFC44F), shape: BoxShape.circle),
                child: const Icon(Icons.workspace_premium, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Текущий тариф', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    Text(_appState.subscriptionPlan, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              // При крупном шрифте кнопка слегка сжимается, а не вылезает за край
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: FilledButton(
                onPressed: _showFreezeDialog,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFF9E3F1),
                  foregroundColor: AppColors.primaryText,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                child: Text(_appState.isFrozen ? 'Разморозить' : 'Заморозить'),
                  ),
                ),
              ),
            ],
          ),
          if (_appState.isFrozen) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.soft(const Color(0xFFE3F0FF)),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Заморожен до ${Formatters.dayLabel(_appState.frozenUntil ?? DateTime.now())}',
                style: TextStyle(
                  color: AppColors.onSoft(const Color(0xFF1565C0)),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: _appState.planTotalCredits == 0 ? 0 : _appState.usedPlanCredits / _appState.planTotalCredits,
              minHeight: 7,
              backgroundColor: AppColors.isDark ? Colors.white24 : const Color(0xFFF6E1EC),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primaryBright),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Использовано ${_appState.usedPlanCredits} из ${_appState.planTotalCredits} кр. · действует до ${_appState.subscriptionExpiry}',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildPackages() {
    final packages = _packages;
    if (packages == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: _packagesFailed
              ? Column(
                  children: [
                    Text('Не удалось загрузить пакеты', style: TextStyle(color: AppColors.muted)),
                    TextButton(onPressed: _loadPackages, child: const Text('Повторить')),
                  ],
                )
              : const CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    return Column(
      children: [
        for (final pkg in packages)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: _glass.copyWith(
                border: pkg.popular ? Border.all(color: AppColors.primary, width: 2) : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.monetization_on_outlined, color: AppColors.primary, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          children: [
                            Text(
                              pkg.name,
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primaryText),
                            ),
                            if (pkg.popular) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'ХИТ',
                                  style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${pkg.credits} кредитов / месяц',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '${Formatters.formatSum(pkg.pricePerCredit)}/кр.',
                          style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Цена и кнопка: при крупном шрифте слегка сжимаются
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(Formatters.formatSum(pkg.price), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      FilledButton(
                        onPressed: () => _buyPackage(pkg),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        child: Text(pkg.name == _appState.subscriptionPlan ? 'Продлить' : 'Купить'),
                      ),
                    ],
                  ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
