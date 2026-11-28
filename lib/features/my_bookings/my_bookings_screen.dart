import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/services/app_state_service.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repository_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/models/booking_rules.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/result.dart';
import '../../core/utils/uuid.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import '../client_qr/client_qr_modal.dart';
import 'leave_review_modal.dart';
import 'reschedule_booking_modal.dart';
import '../../core/l10n/app_locale.dart';

class MyBookingsScreen extends StatefulWidget {
  final VoidCallback onBookNew;
  final ValueChanged<String>? onOpenSalon;

  /// «Назад» (например, в профиль). Если не задан, кнопки нет: экран открыт из нижней панели
  final VoidCallback? onBack;

  /// 0 — Активные, 1 — Прошедшие, 2 — Отменённые
  final int initialTab;

  const MyBookingsScreen({super.key, required this.onBookNew, this.onOpenSalon, this.onBack, this.initialTab = 0});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late final _appState = AppScope.read(context).appState;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2));
    _appState.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _confirmCancel(BookingItem booking) {
    final diff = booking.timeUntilAppointment;
    final int hours = diff.isNegative ? 0 : diff.inHours;
    final int minutes = diff.isNegative ? 0 : (diff.inMinutes % 60);
    final remainingStr = diff.isNegative ? 'время визита уже наступило' : '$hours ч $minutes мин';

    // Строгое правило сервиса: отмена запрещена, если до визита осталось менее 2 часов (< 120 минут)
    if (!booking.canCancel) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.lock_clock, color: Colors.redAccent, size: 24),
              SizedBox(width: 8),
              Expanded(
                child: Text('Отмена невозможна', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'По правилам сервиса отмена визита разрешена строго не позднее чем за 2 часа до начала записи.',
                style: TextStyle(fontSize: 13, color: AppColors.ink, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.soft(const Color(0xFFFFECEF)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined, color: AppColors.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'До вашего приёма осталось: $remainingStr (менее 2 часов). Запись зафиксирована за мастером, списание подтверждено.',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryText),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Понятно',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
      return;
    }

    // Если осталось >= 2 часов (120 минут). Ключ идемпотентности привязан к этому диалогу:
    // двойной тап по «Отменить» не вернёт кредиты дважды.
    final cancelKey = Uuid.v4();
    var submitting = false;
    final refundNote = switch (booking.paymentMethod) {
      PaymentMethods.credits => 'На баланс вернутся ${booking.credits} кр.',
      PaymentMethods.online =>
        booking.paidAmount == null
            ? 'Оплата вернётся на карту полностью.'
            : 'Оплата ${Formatters.formatSum(booking.paidAmount!)} вернётся на карту полностью.',
      _ => 'Оплата не списывалась — запись просто отменится.',
    };
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Отменить запись?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        content: Text(
          'До визита осталось $hours ч $minutes мин.\n\n$refundNote',
          style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Назад', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.soft(const Color(0xFFFFECEF)),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              if (submitting) return; // повторный тап
              submitting = true;
              Navigator.pop(ctx);
              try {
                final result = await AppScope.read(context).bookings.cancel(
                  bookingId: booking.id,
                  idempotencyKey: cancelKey,
                );
                if (!mounted) return;
                switch (result) {
                  case Success(:final value):
                    showAppSnack(
                      context,
                      value.isPaidWithCredits
                          ? 'Запись отменена. ${value.credits} кр. вернулись на баланс.'
                          : value.paymentReceiptId != null
                          ? 'Запись отменена. Оплата возвращается на карту.'
                          : 'Запись отменена.',
                    );
                  case Failure(:final error):
                    showAppSnack(context, error.message);
                }
              } on RepositoryException catch (e) {
                if (mounted) showAppSnack(context, e.message);
              }
            },
            child: const Text(
              'Отменить запись',
              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold),
            ),
          ),
        ],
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
          child: Stack(
            children: [
              // Мягкое розовое свечение в углу, как в Aphra
              if (!AppColors.isDark)
                Positioned(
                  top: -110,
                  right: -80,
                  child: IgnorePointer(
                    child: Container(
                      width: 250,
                      height: 250,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [Color(0x26FF6EB6), Color(0x00FFF9FC)]),
                      ),
                    ),
                  ),
                ),
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                    child: _buildHeader(),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: _buildTabs(),
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildBookingsList(_appState.activeBookings, isActiveTab: true),
                        _buildBookingsList(_appState.completedBookings),
                        _buildBookingsList(_appState.cancelledBookings),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Заголовок по центру; слева круглая кнопка «назад», если экран открыт не из нижней панели
  Widget _buildHeader() {
    final back = widget.onBack;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          if (back != null)
            Material(
              color: AppColors.surface,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: back,
                child: SizedBox.square(dimension: 48, child: Icon(Icons.arrow_back_rounded, size: 25, color: AppColors.ink)),
              ),
            ),
          Expanded(
            child: Text(
              'Мои записи',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
          ),
          if (back != null) const SizedBox(width: 48),
        ],
      ),
    );
  }

  /// Вкладки в белой рамке; выбранная — на розовой подложке (как в Aphra)
  Widget _buildTabs() {
    return Container(
      height: 50,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.isDark ? AppColors.line : const Color(0xFFEADDE5)),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(14)),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: AppColors.primaryText,
        unselectedLabelColor: AppColors.ink,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        tabs: [
          Tab(text: tr('Активные (${_appState.activeBookings.length})')),
          Tab(text: tr('Прошедшие (${_appState.completedBookings.length})')),
          Tab(text: tr('Отмененные (${_appState.cancelledBookings.length})')),
        ],
      ),
    );
  }

  /// До какого момента можно отменить запись: за 2 часа до начала
  String _cancelDeadlineLabel(BookingItem b) {
    final deadline = b.startsAt.subtract(const Duration(minutes: BookingRules.freeCancelMinutes));
    return '${Formatters.dayLabel(deadline)}, ${Formatters.time(deadline)}';
  }

  /// Пометка над списком активных записей: правило отмены и переноса
  Widget _buildCancelRuleNote() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFE9EE),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 20, color: AppColors.primaryText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Отменить или перенести запись можно не позднее чем за 2 часа до её начала.',
                style: TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingsList(List<BookingItem> items, {bool isActiveTab = false}) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.primaryTint, shape: BoxShape.circle),
                child: const Icon(Icons.calendar_month_outlined, size: 36, color: AppColors.primary),
              ),
              const SizedBox(height: 16),
              const Text(
                'Записей не найдено',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'У вас пока нет визитов в этом разделе',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
              if (isActiveTab) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: widget.onBookNew,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  child: const Text('Записаться в салон'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
      itemCount: items.length + (isActiveTab ? 1 : 0),
      itemBuilder: (context, rawIndex) {
        // В «Активных» первой строкой — пометка про срок отмены
        if (isActiveTab && rawIndex == 0) return _buildCancelRuleNote();
        final index = isActiveTab ? rawIndex - 1 : rawIndex;
        return Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: _buildBookingCard(items[index], isActiveTab: isActiveTab),
        );
      },
    );
  }

  /// Плашка статуса записи со значком (как в Aphra)
  Widget _buildStatusPill(BookingStatus status) {
    final (label, color, background, icon) = switch (status) {
      BookingStatus.active => ('Подтверждено', const Color(0xFF14934B), const Color(0xFFE6F8ED), Icons.check_circle),
      BookingStatus.completed => ('Завершено', const Color(0xFF14934B), const Color(0xFFE6F8ED), Icons.check_circle),
      _ => ('Отменено', const Color(0xFFD61B5A), const Color(0xFFFFE5EC), Icons.cancel),
    };
    final fg = AppColors.onSoft(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(color: AppColors.soft(background), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  /// Факт записи: розовый значок и значение
  Widget _fact(IconData icon, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.primaryBright),
        const SizedBox(width: 5),
        Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ],
    );
  }

  /// Кнопка действия карточки: розовая подложка или розовый контур
  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool outlined = false,
    bool muted = false,
  }) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(13));
    const textStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w800);
    final label0 = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return SizedBox(
      height: 43,
      width: double.infinity,
      child: outlined
          ? OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 18),
              label: label0,
              style: OutlinedButton.styleFrom(
                foregroundColor: muted ? AppColors.muted : AppColors.primaryBright,
                side: BorderSide(
                  color: muted ? AppColors.line : (AppColors.isDark ? AppColors.primary : const Color(0xFFFF83C5)),
                  width: 1.4,
                ),
                shape: shape,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: textStyle,
              ),
            )
          : FilledButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 18),
              label: label0,
              style: FilledButton.styleFrom(
                minimumSize: Size.zero,
                foregroundColor: AppColors.primaryBright,
                backgroundColor: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFE7F3),
                shape: shape,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: textStyle,
              ),
            ),
    );
  }

  Widget _buildBookingCard(BookingItem b, {required bool isActiveTab}) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(15)),
                  child: const Icon(Icons.event_available_outlined, color: AppColors.primary, size: 30),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              b.serviceName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildStatusPill(b.status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: widget.onOpenSalon == null ? null : () => widget.onOpenSalon!(b.salonId),
                        child: Text(
                          '${b.salonName} · ${b.masterName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 7,
                        children: [
                          _fact(Icons.calendar_today_outlined, b.date),
                          _fact(Icons.access_time_rounded, b.time),
                          _fact(Icons.account_balance_wallet_outlined, b.priceLabel),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Divider(height: 1, color: AppColors.isDark ? AppColors.line : const Color(0xFFF0EAF0)),
            ),
            Row(
              children: [
                Icon(Icons.schedule_rounded, size: 16, color: AppColors.muted),
                const SizedBox(width: 5),
                Text(b.durationLabel, style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
            if (isActiveTab) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _actionButton(
                      icon: Icons.edit_calendar_outlined,
                      label: 'Перенести',
                      onTap: () async {
                        if (!b.canReschedule) {
                          showAppSnack(context, 'Перенос недоступен: до визита меньше 2 часов.');
                          return;
                        }
                        final moved = await RescheduleBookingModal.show(context, b);
                        if (moved != null && mounted) {
                          showAppSnack(context, 'Запись перенесена на ${moved.date}, ${moved.time}');
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _actionButton(
                      icon: Icons.qr_code_rounded,
                      label: 'QR визита',
                      onTap: () => ClientQrModal.show(context, booking: b),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _actionButton(
                icon: b.canCancel ? Icons.close_rounded : Icons.lock_clock,
                label: b.canCancel ? 'Отменить запись (до ${_cancelDeadlineLabel(b)})' : 'Отмена заблокирована (< 2 ч до визита)',
                outlined: true,
                muted: b.canCancel,
                onTap: () => _confirmCancel(b),
              ),
            ] else if (b.status == BookingStatus.completed) ...[
              const SizedBox(height: 12),
              if (b.reviewRating != null)
                _buildReviewSummary(b)
              else if (!b.isReviewWindowOpen)
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 14, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Отзыв можно оставить в течение 7 дней после визита',
                        style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                      ),
                    ),
                  ],
                )
              else
                _actionButton(
                  icon: Icons.star_border_rounded,
                  label: 'Оставить отзыв о визите',
                  outlined: true,
                  onTap: () async {
                    final res = await LeaveReviewModal.show(context, b);
                    if (res == true && mounted) {
                      showAppSnack(context, 'Спасибо за отзыв! Ваша оценка сохранена.');
                    }
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Оставленный отзыв: звёзды, теги, комментарий; пока окно открыто — «Изменить»
  Widget _buildReviewSummary(BookingItem b) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Row(
                children: List.generate(
                  5,
                  (sIndex) => Icon(
                    Icons.star_rounded,
                    size: 18,
                    color: sIndex < (b.reviewRating ?? 0) ? AppColors.primaryBright : AppColors.line,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Ваша оценка: ${b.reviewRating}.0',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (b.reviewTags != null && b.reviewTags!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: b.reviewTags!
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(tag, style: TextStyle(fontSize: 10.5, color: AppColors.muted, fontWeight: FontWeight.w600)),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (b.reviewComment != null && b.reviewComment!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('«${b.reviewComment}»', style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic)),
          ],
          // Пока окно открыто, отзыв можно изменить; потом он закрыт для правки
          if (b.isReviewWindowOpen) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final res = await LeaveReviewModal.show(context, b);
                  if (res == true && mounted) showAppSnack(context, 'Отзыв изменён.');
                },
                icon: Icon(Icons.edit_outlined, size: 14, color: AppColors.primaryText),
                label: Text(
                  'Изменить',
                  style: TextStyle(color: AppColors.primaryText, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
