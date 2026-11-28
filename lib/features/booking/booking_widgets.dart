import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/theme/app_theme.dart';

/// Общие элементы экранов записи и оплаты в стиле Aphra (`salon_details_page.dart`).

/// Шапка: круглая кнопка «назад», по центру заголовок и подзаголовок
class BookingHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;

  const BookingHeader({super.key, required this.title, this.subtitle, required this.onBack});

  @override
  Widget build(BuildContext context) {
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
          Expanded(
            child: Column(
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.muted, fontSize: 13.5),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }
}

/// Белая панель с мягкой тенью
class BookingPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const BookingPanel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: child,
    );
  }
}

/// Белая карточка с тонкой рамкой; выбранная — с розовой рамкой
class SelectableCard extends StatelessWidget {
  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  const SelectableCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.radius = 14,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: selected ? AppColors.primary : AppColors.line, width: selected ? 1.4 : 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Круглая отметка выбора (радиокнопка)
class RadioMark extends StatelessWidget {
  final bool selected;

  const RadioMark({super.key, required this.selected});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 19,
      height: 19,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.primary : (AppColors.isDark ? AppColors.muted : const Color(0xFFC9CBD2)),
          width: 1.6,
        ),
      ),
      child: selected
          ? const DecoratedBox(decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle))
          : null,
    );
  }
}

/// Заголовок раздела; справа — пометка серым или действие розовым (с галочкой, если выбрано)
class BookingSectionTitle extends StatelessWidget {
  final String title;
  final String? note;
  final Color? noteColor;
  final String? action;
  final bool actionSelected;
  final VoidCallback? onAction;

  const BookingSectionTitle(
    this.title, {
    super.key,
    this.note,
    this.noteColor,
    this.action,
    this.actionSelected = false,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: note != null
                ? Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: noteColor ?? AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                  )
                : action == null
                ? null
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onAction,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            action!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 13.5,
                              fontWeight: actionSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          actionSelected ? Icons.check_rounded : Icons.chevron_right_rounded,
                          color: AppColors.primaryText,
                          size: 19,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Плашка удержания слота: мягкий розовый фон; когда остаётся меньше 2 минут — красная
class HoldBanner extends StatelessWidget {
  /// Слот закреплён (идёт отсчёт)
  final bool active;
  final String timer;
  final bool lowTime;

  /// Подсказка под таймером
  final String? hint;

  /// Текст, пока слот не выбран
  final String idleText;

  const HoldBanner({
    super.key,
    required this.active,
    required this.timer,
    required this.lowTime,
    this.hint,
    this.idleText = '',
  });

  @override
  Widget build(BuildContext context) {
    final accent = lowTime ? AppColors.error : AppColors.primaryText;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: lowTime ? AppColors.soft(const Color(0xFFFDECEC)) : AppColors.soft(const Color(0xFFFCE4F0)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: lowTime
              ? AppColors.error.withValues(alpha: 0.5)
              : (AppColors.isDark ? AppColors.line : const Color(0xFFF8D7E9)),
        ),
      ),
      child: Row(
        children: [
          Icon(active ? Icons.access_time_filled_rounded : Icons.touch_app_outlined, size: 20, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: active
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Слот закреплён за вами: ',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink),
                          ),
                          Text(timer, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accent)),
                        ],
                      ),
                      if (hint != null) Text(hint!, style: TextStyle(fontSize: 11, color: AppColors.muted)),
                    ],
                  )
                : Text(idleText, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
          ),
        ],
      ),
    );
  }
}

/// Нижняя панель с главным действием: скруглённый верх, мягкая тень
class BookingActionBar extends StatelessWidget {
  final Widget child;

  const BookingActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(color: Color(0x122B1430), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: child),
      ),
    );
  }
}
