import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/l10n/app_locale.dart';
import '../../core/data/app_dependencies.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repositories/catalog_repository.dart';
import '../../core/data/repositories/slots_repository.dart';
import '../../core/data/repository_exception.dart';
import '../../core/models/booking_draft.dart';
import '../../core/models/booking_rules.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/masters_repository.dart';
import '../../core/services/salons_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/layout/fixed_height_box.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/result.dart';
import '../../core/utils/slot_pricing.dart';
import '../../core/utils/uuid.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import '../../core/widgets/states/async_screen.dart';
import '../../core/widgets/states/not_found_screen.dart';
import 'booking_widgets.dart';

/// Экран бронирования слота (ТЗ M-08)
/// - Выбор услуги и мастера салона
/// - Выбор даты (7 ближайших дней) и свободного слота
/// - Слот закрепляется за клиентом на 10 минут (удержание на сервере); таймер идёт до срока удержания
/// - Способ оплаты: кредиты (с проверкой баланса, заморозки и лимита K-03), онлайн, в салоне
class BookingScreen extends StatelessWidget {
  final String salonId;

  /// `null` — «Любой мастер»
  final String? initialMasterId;
  final MasterServiceItem? initialService;
  final VoidCallback onBack;

  /// Клиент подтвердил запись выбранным способом оплаты ([PaymentMethods]).
  /// `true` — запись оформлена; `false` — отказ или оплата отменена, экран остаётся открытым
  /// (при онлайн-оплате ответ приходит, когда оплата закончилась — экран оплаты лежит поверх этого экрана).
  final Future<bool> Function(BookingDraft draft, String paymentMethod) onConfirm;

  /// Переход к покупке кредитов, если их не хватает
  final VoidCallback? onTopUpCredits;

  const BookingScreen({
    super.key,
    required this.salonId,
    this.initialMasterId,
    this.initialService,
    required this.onBack,
    required this.onConfirm,
    this.onTopUpCredits,
  });

  @override
  Widget build(BuildContext context) {
    return AsyncScreen<SalonDetails?>(
      title: 'Запись на услугу',
      onBack: onBack,
      reloadKey: salonId,
      load: () => AppScope.read(context).catalog.getSalonDetails(salonId),
      builder: (context, details) {
        if (details == null) {
          return NotFoundScreen(
            title: 'Запись на услугу',
            message: 'Салон не найден. Возможно, он больше не принимает записи.',
            onBack: onBack,
          );
        }
        return _BookingView(
          details: details,
          initialMasterId: initialMasterId,
          initialService: initialService,
          onBack: onBack,
          onConfirm: onConfirm,
          onTopUpCredits: onTopUpCredits,
        );
      },
    );
  }
}

class _BookingView extends StatefulWidget {
  final SalonDetails details;
  final String? initialMasterId;
  final MasterServiceItem? initialService;
  final VoidCallback onBack;
  final Future<bool> Function(BookingDraft draft, String paymentMethod) onConfirm;
  final VoidCallback? onTopUpCredits;

  const _BookingView({
    required this.details,
    required this.initialMasterId,
    required this.initialService,
    required this.onBack,
    required this.onConfirm,
    required this.onTopUpCredits,
  });

  @override
  State<_BookingView> createState() => _BookingViewState();
}

class _BookingViewState extends State<_BookingView> with WidgetsBindingObserver {
  static const _anyMaster = 'Любой мастер';

  late final _appState = AppScope.read(context).appState;
  late final AppDependencies _deps;

  late final SalonModel _salon;
  late final List<MasterServiceItem> _services;
  late final List<MasterProfileModel> _salonMasters;
  late List<DateTime> _days;

  String get _salonId => _salon.id;

  late MasterServiceItem? _service;

  /// Выбранный мастер; `null` — «Любой мастер»
  String? _masterId;
  int _selectedDayIndex = 0;
  DateTime? _selectedStart;
  String _paymentMethod = PaymentMethods.credits;

  // Свободные слоты по дням (ключ — дата без времени) и состояние их загрузки
  Map<DateTime, List<DateTime>> _slotsByDay = {};
  bool _slotsLoading = true;
  Object? _slotsError;
  int _slotsRequestId = 0;
  bool _firstSlotsLoad = true;

  // Удержание слота: выдаёт сервер, таймер лишь отсчитывает до его срока
  SlotHold? _hold;
  bool _holding = false;
  Timer? _holdTimer;
  // Обновляется каждую секунду: перерисовывается только надпись таймера, а не весь экран записи
  final _holdSecondsLeft = ValueNotifier<int>(0);

  // Ключ идемпотентности попытки: повтор (двойной тап) не создаст вторую запись
  String _idempotencyKey = Uuid.v4();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deps = AppScope.read(context);
    _salon = widget.details.salon;
    _services = widget.details.services;
    _salonMasters = widget.details.masters;

    _days = _buildDays();

    _service = widget.initialService ?? (_services.isNotEmpty ? _services.first : null);

    // Мастер подходит, только если он работает в этом салоне (проверка по id)
    final initialId = widget.initialMasterId;
    _masterId = initialId != null && _salonMasters.any((m) => m.id == initialId) ? initialId : null;
    _ensureMasterOffersService();

    if (!_creditsAvailableForSalon) _paymentMethod = PaymentMethods.online;
    unawaited(_reloadSlots());
  }

  /// 7 ближайших дней от сегодняшней даты (по часам приложения)
  static List<DateTime> _buildDays() {
    final today = AppClock.now();
    return List.generate(7, (i) => DateTime(today.year, today.month, today.day + i));
  }

  /// Приложение долго пролежало в фоне: наступил следующий день — список дат и слоты устарели
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final fresh = _buildDays();
    if (fresh.first == _days.first) return;
    setState(() {
      _days = fresh;
      _selectedDayIndex = 0;
      _clearSlot();
    });
    unawaited(_reloadSlots());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _holdTimer?.cancel();
    _holdSecondsLeft.dispose();
    final hold = _hold;
    // Экран владеет удержанием, пока жив (экран оплаты лежит поверх него). Ушли без записи — слот
    // возвращается в продажу; если запись создана, удержание уже израсходовано и освобождение ничего не делает.
    if (hold != null) unawaited(_deps.slots.releaseHold(hold.id));
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Данные
  // ---------------------------------------------------------------------------

  bool get _creditsAvailableForSalon => _salon.creditsAccepted && (_service?.creditsPrice ?? 0) > 0;

  /// Мастера салона, оказывающие выбранную услугу
  List<MasterProfileModel> get _mastersForService {
    final service = _service;
    if (service == null) return const [];
    return _salonMasters.where((m) => m.offers(service.id)).toList();
  }

  void _ensureMasterOffersService() {
    if (_masterId == null) return;
    if (!_mastersForService.any((m) => m.id == _masterId)) _masterId = null;
  }

  /// Название салона для отображения
  String get _salonName => _salon.name;

  /// Подпись выбранного мастера для отображения
  String get _masterLabel {
    final id = _masterId;
    if (id == null) return _anyMaster;
    for (final m in _salonMasters) {
      if (m.id == id) return m.shortName;
    }
    return _anyMaster;
  }

  DateTime get _selectedDay => _days[_selectedDayIndex];

  static DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Свободные слоты дня (загружаются с сервера: график мастера, перерывы, чужие записи, прошедшее время)
  List<DateTime> _slotsForDay(int dayIndex) => _slotsByDay[_dayKey(_days[dayIndex])] ?? const [];

  /// Загрузить слоты на все 7 дней. Устаревшие ответы (после смены мастера/услуги) отбрасываются.
  Future<void> _reloadSlots() async {
    final service = _service;
    if (service == null) {
      setState(() => _slotsLoading = false);
      return;
    }
    final requestId = ++_slotsRequestId;
    setState(() {
      _slotsLoading = true;
      _slotsError = null;
    });
    try {
      final result = await _deps.slots.availableSlotsForDays(
        salonId: _salonId,
        masterId: _masterId,
        serviceId: service.id,
        days: _days,
        durationMinutes: service.durationMinutes,
      );
      if (!mounted || requestId != _slotsRequestId) return;
      setState(() {
        _slotsByDay = result;
        _slotsLoading = false;
        // Открываем ближайший день, на который есть свободные слоты
        if (_firstSlotsLoad || _slotsForDay(_selectedDayIndex).isEmpty) {
          final firstFree = List.generate(_days.length, (i) => i).where((i) => _slotsForDay(i).isNotEmpty);
          if (firstFree.isNotEmpty) _selectedDayIndex = firstFree.first;
        }
        _firstSlotsLoad = false;
      });
    } on RepositoryException catch (e) {
      if (!mounted || requestId != _slotsRequestId) return;
      setState(() {
        _slotsLoading = false;
        _slotsError = e;
      });
    }
  }

  /// ТЗ: цена слота = базовая цена × k_slot (вечер после 18:00 — 1.2)
  int _slotCredits(DateTime start) => SlotPricing.credits(_service?.creditsPrice ?? 0, start);

  /// Способ оплаты с учётом доступности кредитов: если кредиты недоступны (например, вечерний слот дороже
  /// баланса), используется онлайн-оплата. Это вычисляемое значение — состояние в build не меняется.
  String get _effectiveMethod =>
      _paymentMethod == PaymentMethods.credits && _creditsBlockReason != null ? PaymentMethods.online : _paymentMethod;

  String? get _creditsBlockReason {
    if (!_creditsAvailableForSalon) return 'Салон не принимает кредиты';
    final start = _selectedStart;
    return _appState.creditsBlockReason(
      salonId: _salonId,
      credits: start == null ? (_service?.creditsPrice ?? 0) : _slotCredits(start),
      dateTime: start ?? _selectedDay,
    );
  }

  // ---------------------------------------------------------------------------
  // Удержание слота
  // ---------------------------------------------------------------------------

  void _startHoldTimer() {
    _holdTimer?.cancel();
    _tickHold();
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tickHold());
  }

  /// Оставшееся время — разница между сроком сервера и текущими часами
  void _tickHold() {
    final hold = _hold;
    // Пока идёт оформление или оплата, срок удержания контролирует их экран
    if (!mounted || hold == null || _submitting) return;
    final left = hold.expiresAt.difference(AppClock.now()).inSeconds;
    if (left > 0) {
      _holdSecondsLeft.value = left;
      return;
    }
    _holdTimer?.cancel();
    setState(() {
      _hold = null;
      _selectedStart = null;
      _holdSecondsLeft.value = 0;
    });
    _showTimeoutDialog();
    unawaited(_reloadSlots());
  }

  /// Сбросить выбор и освободить удержание (смена даты, мастера, услуги)
  void _clearSlot() {
    _holdTimer?.cancel();
    final hold = _hold;
    _hold = null;
    _selectedStart = null;
    _holdSecondsLeft.value = 0;
    _idempotencyKey = Uuid.v4();
    if (hold != null) unawaited(_deps.slots.releaseHold(hold.id));
  }

  /// Выбор слота: просим сервер закрепить его за клиентом (прежнее удержание заменяется)
  Future<void> _onSlotSelected(DateTime start) async {
    if (_holding || _submitting) return;
    final previous = _hold;
    setState(() {
      _holding = true;
      _selectedStart = start;
    });
    final service = _service!;
    try {
      final result = await _deps.slots.holdSlot(
        salonId: _salonId,
        masterId: _masterId,
        serviceId: service.id,
        startsAt: start,
        durationMinutes: service.durationMinutes,
        replaceHoldId: previous?.id,
      );
      if (!mounted) {
        if (result case Success(:final value)) unawaited(_deps.slots.releaseHold(value.id));
        return;
      }
      switch (result) {
        case Success(:final value):
          setState(() {
            _hold = value;
            _idempotencyKey = Uuid.v4();
          });
          _startHoldTimer();
        case Failure(:final error):
          _holdTimer?.cancel();
          setState(() {
            _hold = null;
            _selectedStart = null;
            _holdSecondsLeft.value = 0;
          });
          showAppSnack(context, error.message);
          unawaited(_reloadSlots()); // слот мог занять другой клиент — обновляем список
      }
    } on RepositoryException catch (e) {
      if (!mounted) return;
      _holdTimer?.cancel();
      setState(() {
        _hold = null;
        _selectedStart = null;
      });
      showAppSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _holding = false);
    }
  }

  void _showTimeoutDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.timer_off_outlined, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text('Время брони истекло', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          content: Text(
            '10 минут удержания слота истекли, и он снова доступен другим клиентам. Выберите время повторно.',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text(
                'Выбрать время',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  String _formatTimer(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  // ---------------------------------------------------------------------------
  // Действия
  // ---------------------------------------------------------------------------

  void _pickService() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppSheetHandle(),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('Выберите услугу', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: _services.map((s) {
                    final isSelected = s.id == _service?.id;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(
                        s.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                          color: isSelected ? AppColors.primary : AppColors.ink,
                        ),
                      ),
                      subtitle: Text(
                        '${s.duration} · ${Formatters.formatSum(s.sumPrice)}',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      trailing: Text(
                        s.creditsPrice > 0 ? Formatters.formatCredits(s.creditsPrice) : '',
                        style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryText),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _service = s;
                          _ensureMasterOffersService();
                          // Другая услуга — другая длительность: прежний слот мог перестать подходить
                          _clearSlot();
                          if (!_creditsAvailableForSalon && _paymentMethod == PaymentMethods.credits) {
                            _paymentMethod = PaymentMethods.online;
                          }
                        });
                        unawaited(_reloadSlots());
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirm() async {
    final service = _service;
    final hold = _hold;
    final start = _selectedStart;
    if (_submitting || _holding || service == null || hold == null || start == null) return;

    // Слот выбрали давно (идёт удержание): к моменту подтверждения он мог оказаться слишком близко или в прошлом
    if (start.isBefore(AppClock.now().add(const Duration(minutes: BookingRules.minLeadMinutes)))) {
      setState(_clearSlot);
      showAppSnack(context, 'Это время уже слишком близко. Выберите другое.');
      unawaited(_reloadSlots());
      return;
    }

    setState(() => _submitting = true);
    final draft = BookingDraft(
      salonId: _salonId,
      salonName: _salonName,
      serviceId: service.id,
      serviceName: service.name,
      durationMinutes: service.durationMinutes,
      masterId: _masterId,
      masterName: _masterLabel,
      dateTime: start,
      baseCredits: service.creditsPrice,
      sumPrice: service.sumPrice,
      holdId: hold.id,
      holdExpiresAt: hold.expiresAt,
      idempotencyKey: _idempotencyKey,
    );

    var accepted = false;
    try {
      accepted = await widget.onConfirm(draft, _effectiveMethod);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (accepted) {
      _holdTimer?.cancel();
    } else {
      // Отказ или оплата отменена: удержание остаётся нашим, а следующая попытка — новый запрос с новым ключом
      _idempotencyKey = Uuid.v4();
      if (mounted) _tickHold(); // за время оплаты удержание могло истечь
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      // Как в Aphra: межстрочный интервал плотнее, чем у основного текста темы
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              BookingHeader(title: 'Запись на услугу', subtitle: _salonName, onBack: widget.onBack),
              Expanded(
                child: _service == null
                    ? Center(
                        child: Text('В этом салоне пока нет услуг для записи', style: TextStyle(color: AppColors.muted)),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(AppSizes.screenPadding, 6, AppSizes.screenPadding, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHoldTimerBanner(),
                            const SizedBox(height: 12),
                            _buildServiceSummary(),
                            const SizedBox(height: 22),
                            _buildMasterSelector(),
                            const SizedBox(height: 22),
                            _buildDateSelector(),
                            const SizedBox(height: 22),
                            _buildTimeSlots(),
                            const SizedBox(height: 24),
                            _buildPaymentMethodSelector(),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _service == null ? null : _buildBottomConfirmation(),
    );
  }

  /// ТЗ M-08: Индикатор удержания слота на 10 минут
  Widget _buildHoldTimerBanner() => ValueListenableBuilder<int>(
    valueListenable: _holdSecondsLeft,
    builder: (context, secondsLeft, _) => HoldBanner(
      active: _hold != null,
      timer: _formatTimer(secondsLeft),
      lowTime: _hold != null && secondsLeft < 120,
      hint: 'Подтвердите запись, пока таймер не истёк',
      idleText: 'Выберите время — слот закрепится за вами на 10 минут',
    ),
  );

  /// Карточка выбранной услуги (как в Aphra): фото, название и цена, салон и мастер, длительность, рейтинг, кредиты
  Widget _buildServiceSummary() {
    final service = _service!;
    final canChange = _services.length > 1;
    final muted = TextStyle(color: AppColors.muted, fontSize: 12.5);
    return SelectableCard(
      selected: false,
      onTap: canChange ? _pickService : null,
      radius: 18,
      padding: const EdgeInsets.all(11),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.asset(
              _salon.imageAsset,
              width: 66,
              height: 66,
              fit: BoxFit.cover,
              cacheWidth: 200,
              errorBuilder: (_, _, _) => Container(
                width: 66,
                height: 66,
                color: AppColors.primaryTint,
                child: const Icon(Icons.spa, color: AppColors.primary, size: 30),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (canChange) Icon(Icons.chevron_right_rounded, color: AppColors.primaryText, size: 20),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '$_salonName · $_masterLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 6),
                // Длительность, рейтинг и цена; при крупном шрифте переносятся на следующую строку
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule_rounded, color: AppColors.muted, size: 15),
                        const SizedBox(width: 3),
                        Text(service.duration, style: muted),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 16),
                        const SizedBox(width: 2),
                        Text('${_salon.rating} (${_salon.reviewsCount})', style: muted),
                      ],
                    ),
                    Text(
                      Formatters.formatSum(service.sumPrice),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Мастера: «Любой мастер» — действие справа от заголовка; ниже карточки мастеров, по четыре на ширину экрана
  Widget _buildMasterSelector() {
    final masters = _mastersForService;
    void select(String? id) {
      setState(() {
        _masterId = id;
        _clearSlot();
      });
      unawaited(_reloadSlots());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookingSectionTitle(
          'Мастер',
          action: _anyMaster,
          actionSelected: _masterId == null,
          onAction: () => select(null),
        ),
        if (masters.isNotEmpty) ...[
          const SizedBox(height: 12),
          FixedHeightBox(
            height: 138,
            child: LayoutBuilder(
              builder: (context, constraints) => ListView.builder(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemExtent: (constraints.maxWidth + 7) / 4,
                itemCount: masters.length,
                itemBuilder: (context, index) {
                  final master = masters[index];
                  final isSelected = master.id == _masterId;
                  return Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: SelectableCard(
                      selected: isSelected,
                      onTap: () => select(master.id),
                      padding: const EdgeInsets.fromLTRB(4, 9, 4, 8),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : (AppColors.isDark ? AppColors.line : const Color(0xFFF3B9DD)),
                                width: isSelected ? 2 : 1.2,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 26,
                              backgroundColor: AppColors.primaryTint,
                              backgroundImage: AssetImage(master.avatarAsset),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            master.shortName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 14),
                              const SizedBox(width: 2),
                              Text('${master.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Даты: семь дней во всю ширину; занятые дни приглушены
  Widget _buildDateSelector() {
    final selected = _selectedDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookingSectionTitle(
          'Выберите дату',
          // Месяц переводится отдельно: в словаре есть «ноя», но не «ноя 2026»
          note: '${tr(Formatters.monthsShort[selected.month - 1])} ${selected.year}',
        ),
        const SizedBox(height: 12),
        FixedHeightBox(
          height: 66,
          child: Row(
            children: [
              for (var index = 0; index < _days.length; index++) ...[
                if (index > 0) const SizedBox(width: 6),
                Expanded(child: _buildDateTile(index)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDateTile(int index) {
    final d = _days[index];
    final isSelected = index == _selectedDayIndex;
    final isFull = !_slotsLoading && _slotsForDay(index).isEmpty;
    final caption = index == 0 ? 'Сег.' : (index == 1 ? 'Завт.' : Formatters.weekDaysShort[d.weekday - 1]);
    final secondary = TextStyle(color: isSelected ? Colors.white : AppColors.muted, fontSize: 12);
    return Opacity(
      opacity: isFull ? 0.45 : 1,
      child: GestureDetector(
        onTap: isFull || _holding || _submitting
            ? null
            : () => setState(() {
                _selectedDayIndex = index;
                _clearSlot();
              }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(13),
            border: isSelected ? null : Border.all(color: AppColors.line),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(caption, style: secondary),
                  const SizedBox(height: 3),
                  Text(
                    '${d.day}',
                    style: TextStyle(
                      color: isSelected ? Colors.white : AppColors.ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(Formatters.monthsShort[d.month - 1], style: secondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimeSlots() {
    final slots = _slotsForDay(_selectedDayIndex);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookingSectionTitle(
          'Доступное время',
          note: _selectedStart == null ? null : 'Выбрано: ${Formatters.time(_selectedStart!)}',
          noteColor: AppColors.primaryText,
        ),
        const SizedBox(height: 12),
        if (_slotsLoading || _slotsError != null)
          AsyncSection(
            isLoading: _slotsLoading,
            error: _slotsError,
            onRetry: () => unawaited(_reloadSlots()),
            minHeight: 96,
            child: const SizedBox.shrink(),
          )
        else if (slots.isEmpty)
          BookingPanel(
            child: Text(
              'На этот день свободного времени нет. Выберите другую дату или другого мастера.',
              style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 24) / 4;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: slots.map((start) {
                  final isSelected = _selectedStart == start;
                  final costLabel = _creditsAvailableForSalon ? '${_slotCredits(start)} кр.' : 'свободно';
                  return GestureDetector(
                    onTap: _holding || _submitting ? null : () => _onSlotSelected(start),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: width,
                      height: 46,
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primary : AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: isSelected ? null : Border.all(color: AppColors.line),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Formatters.time(start),
                              style: TextStyle(
                                color: isSelected ? Colors.white : AppColors.ink,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              costLabel,
                              style: TextStyle(color: isSelected ? Colors.white : AppColors.muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        if (_creditsAvailableForSalon) ...[
          const SizedBox(height: 8),
          Text(
            'Вечерние слоты с 18:00 стоят на 20% больше кредитов',
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ],
      ],
    );
  }

  Widget _buildPaymentMethodSelector() {
    final creditsReason = _creditsBlockReason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BookingSectionTitle('Способ оплаты'),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildPayOption(
                  method: PaymentMethods.credits,
                  title: 'Кредиты',
                  subtitle: creditsReason ?? 'Баланс: ${_appState.clientCredits}',
                  icon: null,
                  enabled: creditsReason == null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPayOption(
                  method: PaymentMethods.online,
                  title: 'Онлайн',
                  subtitle: 'Click, Payme, Uzum',
                  icon: Icons.credit_card,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPayOption(
                  method: PaymentMethods.inSalon,
                  title: 'В салоне',
                  subtitle: 'При визите',
                  icon: Icons.storefront_outlined,
                ),
              ),
            ],
          ),
        ),
        if (creditsReason != null && creditsReason.startsWith('Не хватает') && widget.onTopUpCredits != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onTopUpCredits,
              icon: const Icon(Icons.add_circle_outline, size: 16, color: AppColors.primary),
              label: const Text(
                'Пополнить кредиты',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
              ),
            ),
          ),
      ],
    );
  }

  /// Карточка способа оплаты (как в Aphra): радиокнопка и значок, название, пояснение
  Widget _buildPayOption({
    required String method,
    required String title,
    required String subtitle,
    required IconData? icon,
    bool enabled = true,
  }) {
    final isSelected = enabled && _effectiveMethod == method;
    final iconColor = isSelected ? AppColors.primary : AppColors.ink;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: SelectableCard(
        selected: isSelected,
        onTap: enabled ? () => setState(() => _paymentMethod = method) : null,
        padding: const EdgeInsets.fromLTRB(10, 11, 8, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RadioMark(selected: isSelected),
                const SizedBox(width: 10),
                if (icon != null)
                  Icon(icon, color: iconColor, size: 22)
                else
                  CustomPaint(size: const Size(18, 22), painter: _CoinsPainter(iconColor)),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: enabled ? AppColors.muted : AppColors.primaryText, fontSize: 11, height: 1.25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomConfirmation() {
    final effectiveMethod = _effectiveMethod;

    final start = _selectedStart;
    final service = _service!;
    final String buttonText;
    if (start == null) {
      buttonText = 'Выберите время';
    } else if (_hold == null) {
      buttonText = 'Закрепляем слот…';
    } else if (effectiveMethod == PaymentMethods.credits) {
      buttonText = 'Записаться · ${_slotCredits(start)} кр.';
    } else if (effectiveMethod == PaymentMethods.online) {
      buttonText = 'К оплате · ${Formatters.formatSum(service.sumPrice)}';
    } else {
      buttonText = 'Записаться · оплата в салоне';
    }

    return BookingActionBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (start != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${Formatters.dayLabel(start)}, ${Formatters.time(start)} · $_masterLabel',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
            ),
          AppGradientButton(
            text: buttonText,
            isLoading: _submitting,
            onPressed: _hold == null || _holding ? null : _confirm,
          ),
          const SizedBox(height: 6),
          Text(
            'Бесплатная отмена и перенос — не позднее чем за 2 часа до визита',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Значок кредитов — стопка монет (как в Aphra)
class _CoinsPainter extends CustomPainter {
  const _CoinsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;
    final coin = size.height / 4;
    for (var index = 0; index < 4; index++) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          1,
          1 + index * (coin - 0.6),
          size.width - 1,
          1 + index * (coin - 0.6) + coin,
          Radius.circular(coin / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CoinsPainter oldDelegate) => oldDelegate.color != color;
}
