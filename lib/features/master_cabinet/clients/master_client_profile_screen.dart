import 'package:flutter/material.dart' hide Text;
import '../../../core/data/app_scope.dart';
import '../../../core/data/repositories/master_cabinet_repository.dart';
import '../../../core/l10n/app_text.dart';
import '../../../core/models/booking_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/avatars/avatar_image.dart';
import '../../../core/widgets/states/async_screen.dart';

/// Профиль клиента глазами мастера: открывается из уведомления о записи.
/// Показывает, кто записался, и как этот клиент ходит именно к этому мастеру.
class MasterClientProfileScreen extends StatelessWidget {
  final String clientId;
  final VoidCallback onBack;

  const MasterClientProfileScreen({super.key, required this.clientId, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.read(context).masterCabinet;
    return AsyncScreen<MasterClientProfile?>(
      title: 'Профиль клиента',
      onBack: onBack,
      load: () => repo.clientProfile(clientId),
      builder: (context, profile) => Scaffold(
        backgroundColor: AppColors.canvas,
        body: DefaultTextStyle.merge(
          style: TextStyle(height: 1.2, color: AppColors.ink),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _header(),
                Expanded(child: profile == null ? _notFound() : _content(profile)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Шапка: круглая белая «назад», заголовок по центру (как в Aphra)
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Material(
            color: AppColors.surface,
            shape: const CircleBorder(),
            elevation: 1.5,
            shadowColor: const Color(0x332B1430),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onBack,
              child: SizedBox.square(
                dimension: 40,
                child: Icon(Icons.arrow_back_rounded, color: AppColors.ink, size: 21),
              ),
            ),
          ),
          const Expanded(
            child: Text(
              'Профиль клиента',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _notFound() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        'Клиент не найден. Возможно, у вас нет записей этого клиента.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: AppColors.muted),
      ),
    ),
  );

  Widget _content(MasterClientProfile p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        Center(child: _avatar(p)),
        const SizedBox(height: 12),
        Center(
          child: Text(
            p.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            _stat('${p.completedVisits}', 'Визитов у вас', Icons.check_circle_outline),
            const SizedBox(width: 8),
            _stat('${p.upcoming.length}', 'Предстоящих', Icons.event_available_outlined),
            const SizedBox(width: 8),
            _stat('${p.cancelledCount}', 'Отмен', Icons.event_busy_outlined),
          ],
        ),
        const SizedBox(height: 22),
        _sectionTitle('Предстоящие записи'),
        if (p.upcoming.isEmpty) _empty('Предстоящих записей нет') else ...p.upcoming.map(_bookingCard),
        const SizedBox(height: 18),
        _sectionTitle('История'),
        if (p.history.isEmpty) _empty('Прошлых записей пока нет') else ...p.history.map(_bookingCard),
      ],
    );
  }

  /// Фото клиента в розово-сиреневом кольце, как в профиле Aphra
  Widget _avatar(MasterClientProfile p) {
    final avatar = p.avatar;
    return Container(
      width: 104,
      height: 104,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [AppColors.primaryBright, Color(0xFFB74EF0)]),
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
        child: ClipOval(
          child: avatar == null
              ? ColoredBox(
                  color: AppColors.primaryTint,
                  child: const Center(child: Icon(Icons.person, size: 52, color: AppColors.primary)),
                )
              : Image(
                  image: avatarProvider(avatar),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.person, size: 52, color: AppColors.primary),
                ),
        ),
      ),
    );
  }

  /// Плитка показателя на розовом фоне
  Widget _stat(String value, String label, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFF3F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Icon(icon, size: 24, color: AppColors.primaryBright),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
  );

  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
  );

  /// Запись: белая строка со значком на розовой плитке и плашкой статуса (как в «Моих записях»)
  Widget _bookingCard(MasterClientBooking b) {
    final (label, color, background) = switch (b.status) {
      BookingStatus.active => ('Подтверждено', AppColors.successText, AppColors.successBg),
      BookingStatus.completed => ('Завершено', AppColors.successText, AppColors.successBg),
      BookingStatus.cancelled => (
        'Отменено',
        AppColors.onSoft(const Color(0xFFD61B5A)),
        AppColors.soft(const Color(0xFFFFE5EC)),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(19),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(13)),
                child: Icon(
                  b.status == BookingStatus.cancelled ? Icons.event_busy_outlined : Icons.event_available_outlined,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.serviceName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(
                      '${Formatters.dayLabel(b.startsAt)}, ${Formatters.time(b.startsAt)} · ${b.priceLabel}',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
                child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
