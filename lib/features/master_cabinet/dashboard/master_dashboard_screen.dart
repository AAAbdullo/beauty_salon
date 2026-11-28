import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../../core/l10n/app_text.dart';
import '../../../core/data/app_scope.dart';
import '../../../core/data/repository_exception.dart';
import '../../../core/data/repositories/master_cabinet_repository.dart';
import '../../../core/widgets/states/async_screen.dart';
import '../../../core/services/master_cabinet_store.dart';
import '../../../core/services/masters_repository.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/sheets/app_sheet.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatars/avatar_image.dart';

class MasterDashboardScreen extends StatefulWidget {
  final VoidCallback onOpenSchedule;
  final VoidCallback onOpenEarnings;
  final VoidCallback onScanQr;

  /// Открыть профиль клиента (из уведомлений и списка клиентов месяца)
  final ValueChanged<String>? onOpenClient;

  const MasterDashboardScreen({
    super.key,
    required this.onOpenSchedule,
    required this.onOpenEarnings,
    required this.onScanQr,
    this.onOpenClient,
  });

  @override
  State<MasterDashboardScreen> createState() => _MasterDashboardScreenState();
}

class _MasterDashboardScreenState extends State<MasterDashboardScreen> {
  // Данные кабинета приходят асинхронно: пока грузятся — индикатор, при сбое — «Повторить»
  MasterDashboardData? _data;
  Object? _error;
  bool _isLoading = true;

  // Секция «Записи»: к ней прокручивает нажатие на плитки «Записи сегодня / завтра»
  final _appointmentsKey = GlobalKey();

  /// ТЗ, раздел 6: мастер видит брони на сегодня и завтра.
  bool _showTomorrow = false;

  // Брони и доход — проекции единого стора записей: обновляемся, когда он меняется
  // (новая запись клиента, отмена, подтверждение визита по QR)
  late final _appState = AppScope.read(context).appState;

  @override
  void initState() {
    super.initState();
    _appState.bookingChanges.addListener(_onStateChanged);
    unawaited(_loadProfile());
    unawaited(_load());
  }

  // Номер последнего запроса: ответ на более старый запрос не должен затереть более новый
  int _loadId = 0;

  Future<void> _load({bool silent = false}) async {
    final id = ++_loadId;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final data = await AppScope.read(context).masterCabinet.dashboard();
      if (mounted && id == _loadId) {
        setState(() {
          _data = data;
          _error = null;
          _isLoading = false;
        });
      }
    } on RepositoryException catch (e) {
      // Тихое обновление не затирает уже показанные данные ошибкой
      if (mounted && !silent && id == _loadId) {
        setState(() {
          _error = e;
          _isLoading = false;
        });
      }
    }
  }

  // Записи изменились (новая запись клиента, отмена, визит по QR) — перечитываем данные
  void _onStateChanged() {
    if (mounted) unawaited(_load(silent: true));
  }

  List<MasterAppointment> _appointments({required bool tomorrow}) {
    final data = _data;
    if (data == null) return const [];
    return tomorrow ? data.tomorrow : data.today;
  }

  @override
  void dispose() {
    _appState.bookingChanges.removeListener(_onStateChanged);
    super.dispose();
  }

  VoidCallback get onOpenSchedule => widget.onOpenSchedule;
  VoidCallback get onOpenEarnings => widget.onOpenEarnings;
  VoidCallback get onScanQr => widget.onScanQr;

  int _activeCount({required bool tomorrow}) =>
      _appointments(tomorrow: tomorrow).where((a) => !a.isCancelled).length;

  // Профиль мастера (специализация, услуги) приходит из каталога
  MasterProfileModel? _profile;

  Future<void> _loadProfile() async {
    try {
      final profile = await AppScope.read(context).catalog.getMaster(AppScope.read(context).appState.masterId);
      if (mounted) setState(() => _profile = profile);
    } on RepositoryException {
      // Остаёмся с подписями по умолчанию
    }
  }

  int get _nowMinutes {
    final now = AppClock.now();
    return now.hour * 60 + now.minute;
  }

  /// Ближайшая неотменённая бронь: ещё не закончившаяся сегодня, иначе первая завтрашняя
  ({MasterAppointment appointment, bool tomorrow})? get _nextAppointment {
    final today = _appointments(tomorrow: false).where((a) => a.isActive && a.time.end > _nowMinutes).toList()
      ..sort((a, b) => a.time.start.compareTo(b.time.start));
    if (today.isNotEmpty) return (appointment: today.first, tomorrow: false);
    final tomorrow = _appointments(tomorrow: true).where((a) => a.isActive).toList()
      ..sort((a, b) => a.time.start.compareTo(b.time.start));
    if (tomorrow.isNotEmpty) return (appointment: tomorrow.first, tomorrow: true);
    return null;
  }

  String _startsInLabel(MasterAppointment a, bool tomorrow) {
    if (tomorrow) return 'Завтра в ${formatMinutes(a.time.start)}';
    final diff = a.time.start - _nowMinutes;
    if (diff <= 0) return 'Идёт сейчас';
    if (diff < 60) return 'Через $diff мин';
    return 'Через ${diff ~/ 60} ч ${diff % 60} мин';
  }

  /// Услуги и цены мастера (редактирует администратор салона)
  void _openServices() {
    final services = _profile?.services ?? const <MasterServiceItem>[];
    showAppSheet<void>(
      context: context,
      title: 'Мои услуги',
      subtitle: 'Цены и состав услуг настраивает администратор салона',
      builder: (ctx) => services.isEmpty
          ? Padding(
              padding: EdgeInsets.all(20),
              child: Text('Услуги пока не добавлены', style: TextStyle(color: AppColors.muted)),
            )
          : ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              children: services
                  .map(
                    (svc) => ListTile(
                      title: Text(svc.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      subtitle: Text(svc.duration),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Formatters.formatCredits(svc.creditsPrice),
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryText),
                          ),
                          Text(
                            Formatters.formatSum(svc.sumPrice),
                            style: TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTopBar(),
                const SizedBox(height: 14),
                _buildMasterHeader(),
                const SizedBox(height: 18),
                AsyncSection(
                  isLoading: _isLoading && _data == null,
                  error: _data == null ? _error : null,
                  onRetry: _load,
                  minHeight: 240,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildMetricsRow(),
                      const SizedBox(height: 22),
                      _buildNextClientCard(),
                      const SizedBox(height: 22),
                      _buildQuickActions(),
                      const SizedBox(height: 22),
                      KeyedSubtree(key: _appointmentsKey, child: _buildTodayAppointments()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Белая круглая кнопка шапки (как в Aphra)
  Widget _circleButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(dimension: 48, child: Icon(icon, size: 25, color: AppColors.ink)),
      ),
    );
  }

  /// Заголовок раздела (как в Aphra)
  Widget _sectionTitle(String text) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
    );
  }

  /// Белая карточка с мягкой тенью
  Widget _card({required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(14), VoidCallback? onTap}) {
    final radius = BorderRadius.circular(18);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }

  Widget _buildTopBar() {
    final count = _data?.notifications.length ?? 0;
    return Row(
      children: [
        const Expanded(child: Text('Сегодня', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _circleButton(icon: Icons.notifications_none_rounded, onTap: _openNotifications),
            if (count > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.primaryBright, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '$count',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 10),
        _circleButton(icon: Icons.qr_code_scanner_rounded, onTap: onScanQr),
      ],
    );
  }

  Widget _buildMasterHeader() {
    final appState = AppScope.read(context).appState;
    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            // Фото в розово-сиреневом кольце, как в профиле Aphra
            Container(
              width: 84,
              height: 84,
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [AppColors.primaryBright, Color(0xFFB74EF0)]),
              ),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                child: ClipOval(
                  child: Image(
                    image: avatarProvider(appState.masterAvatar),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: AppColors.primaryTint,
                      child: const Icon(Icons.person, color: AppColors.primary, size: 44),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 2,
              bottom: 6,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: const Color(0xFF2DD45B),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      appState.masterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22, height: 1.1, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.auto_awesome, color: AppColors.primaryBright, size: 19),
                ],
              ),
              const SizedBox(height: 3),
              Text(_profile?.specialty ?? 'Мастер салона', style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _softPill(Icons.storefront_outlined, appState.masterSalon),
                  _softPill(
                    Icons.event_available_outlined,
                    'Сегодня: ${Formatters.plural(_activeCount(tomorrow: false), 'запись', 'записи', 'записей')}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Розовая плашка со значком
  Widget _softPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFBE6F3),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.primaryText, size: 14),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.primaryText),
            ),
          ),
        ],
      ),
    );
  }

  /// Нажатие на «Записи сегодня / завтра»: переключает день и прокручивает к списку записей
  void _showAppointments({required bool tomorrow}) {
    setState(() => _showTomorrow = tomorrow);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _appointmentsKey.currentContext;
      if (target == null || !mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    });
  }

  /// Клиенты текущего месяца: нажатие открывает профиль клиента
  void _openMonthClients() {
    final clients = _data?.monthClients ?? const <MasterMonthClient>[];
    showAppSheet<void>(
      context: context,
      title: 'Клиенты в этом месяце',
      subtitle: clients.isEmpty ? null : 'Нажмите на клиента, чтобы открыть его профиль',
      builder: (ctx) => clients.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Text('В этом месяце ещё нет подтверждённых визитов', style: TextStyle(color: AppColors.muted)),
            )
          : ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              children: [
                for (final c in clients)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primaryTint,
                      child: const Icon(Icons.person, color: AppColors.primary),
                    ),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(Formatters.plural(c.visits, 'визит', 'визита', 'визитов')),
                    trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                    onTap: () {
                      Navigator.pop(ctx);
                      widget.onOpenClient?.call(c.clientId);
                    },
                  ),
              ],
            ),
    );
  }

  /// Четыре плитки показателей на розовом фоне (как статистика в профиле Aphra)
  Widget _buildMetricsRow() {
    final metrics = <(String, String, IconData, VoidCallback)>[
      ('${_activeCount(tomorrow: false)}', 'Записи\nсегодня', Icons.calendar_today_outlined, () => _showAppointments(tomorrow: false)),
      ('${_activeCount(tomorrow: true)}', 'Записи\nзавтра', Icons.event_outlined, () => _showAppointments(tomorrow: true)),
      ('${_data?.monthClients.length ?? 0}', 'Клиенты\nв этом месяце', Icons.people_outline, _openMonthClients),
      (
        Formatters.formatSum(_data?.revenueToday ?? 0).replaceAll(' сум', ''),
        'Выручка\nсегодня (сум)',
        Icons.bar_chart_outlined,
        onOpenEarnings,
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < metrics.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == metrics.length - 1 ? 0 : 8),
              child: Material(
                color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFF3F9),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: metrics[i].$4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                    child: Column(
                      children: [
                        Icon(metrics[i].$3, color: AppColors.primaryBright, size: 24),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(metrics[i].$1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          metrics[i].$2,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(fontSize: 10, color: AppColors.muted, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNextClientCard() {
    final next = _nextAppointment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _sectionTitle('Ближайший клиент')),
            if (next != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFE9EE),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 13, color: AppColors.primaryText),
                    const SizedBox(width: 4),
                    Text(
                      _startsInLabel(next.appointment, next.tomorrow),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primaryText),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (next == null)
          _card(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.event_available_outlined, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('На сегодня и завтра записей нет', style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
                ),
              ],
            ),
          )
        else
          _card(
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: AppColors.primaryTint,
                      backgroundImage: next.appointment.clientAvatar != null
                          ? avatarProvider(next.appointment.clientAvatar!)
                          : null,
                      child: next.appointment.clientAvatar == null
                          ? const Icon(Icons.person, color: AppColors.primary)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(next.appointment.clientName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(next.appointment.serviceName, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              _fact(Icons.access_time_rounded, next.appointment.time.label),
                              _fact(Icons.location_on_outlined, AppScope.read(context).appState.masterSalon),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!next.tomorrow) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onScanQr,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                      label: const Text('Принять по QR'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  /// Факт: розовый значок и значение
  Widget _fact(IconData icon, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.primaryBright),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  /// Быстрые действия — сетка белых карточек: значок и стрелка сверху, подпись снизу (как в Aphra)
  Widget _buildQuickActions() {
    final actions = <(String, String, IconData, VoidCallback)>[
      ('График', 'Рабочие дни и часы', Icons.calendar_month_outlined, onOpenSchedule),
      ('Сканер', 'Подтвердить визит', Icons.qr_code_scanner_rounded, onScanQr),
      ('Доход', 'История выплат и баланс', Icons.payments_outlined, onOpenEarnings),
      ('Услуги', 'Мои услуги и цены', Icons.grid_view_rounded, _openServices),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Быстрые действия'),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < actions.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == actions.length - 1 ? 0 : 8),
                    child: Material(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(17),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(17),
                        onTap: actions[i].$4,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(9, 9, 7, 9),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Icon(actions[i].$3, color: AppColors.primaryBright, size: 23),
                                  Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 17),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                actions[i].$1,
                                maxLines: 1,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                actions[i].$2,
                                maxLines: 3,
                                style: TextStyle(fontSize: 10, height: 1.15, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTodayAppointments() {
    final list = _appointments(tomorrow: _showTomorrow);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Заголовок уступает место переключателю при крупном шрифте
            Expanded(child: _sectionTitle(_showTomorrow ? 'Записи на завтра' : 'Сегодняшние записи')),
            const SizedBox(width: 8),
            _dayChip('Сегодня', !_showTomorrow, () => setState(() => _showTomorrow = false)),
            const SizedBox(width: 6),
            _dayChip('Завтра', _showTomorrow, () => setState(() => _showTomorrow = true)),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Записей нет', style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
          ),
        ...list.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Opacity(
              opacity: item.isCancelled ? 0.55 : 1,
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(19),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      // Время записи — на розовой плитке
                      Container(
                        width: 58,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(13)),
                        child: Text(
                          '${formatMinutes(item.time.start)}\n${formatMinutes(item.time.end)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryText),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.clientName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(item.serviceName, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (!item.isActive || _showTomorrow)
                        _statusLabel(item)
                      else
                        FilledButton(
                          onPressed: onScanQr,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          child: const Text('Принять'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  /// Переключатель дня — «таблетка»; выбранный день залит розовым
  Widget _dayChip(String text, bool selected, VoidCallback onTap) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : AppColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }

  /// Статус записи — плашка: отменённая красная, остальные зелёные
  Widget _statusLabel(MasterAppointment item) {
    final color = item.isCancelled ? AppColors.onSoft(const Color(0xFFD61B5A)) : AppColors.successText;
    final bg = item.isCancelled ? AppColors.soft(const Color(0xFFFFE5EC)) : AppColors.successBg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(item.status, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
    );
  }

  /// ТЗ, раздел 6: мгновенные уведомления о новых бронях и отменах.
  void _openNotifications() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Уведомления', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final n in _data?.notifications ?? const <MasterNotification>[])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: n.isCancellation ? AppColors.soft(const Color(0xFFFFECEF)) : AppColors.successBg,
                    child: Icon(
                      n.isCancellation ? Icons.event_busy_outlined : Icons.event_available_outlined,
                      color: n.isCancellation ? AppColors.onSoft(const Color(0xFFD64545)) : AppColors.successText,
                    ),
                  ),
                  title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(n.body),
                  trailing: Text(n.timeAgo, style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  // Нажатие открывает профиль клиента, который записался (или отменил запись)
                  onTap: n.clientId == null || widget.onOpenClient == null
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          widget.onOpenClient!(n.clientId!);
                        },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
