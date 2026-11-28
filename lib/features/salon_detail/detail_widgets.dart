import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_locale.dart';
import '../../core/l10n/app_text.dart';
import '../../core/theme/app_theme.dart';

/// Общие элементы страниц салона и мастера в стиле Aphra (`salon_profile_page.dart`).

/// Белая карточка с мягкой тенью
class DetailCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const DetailCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Значок на скруглённой розовой подложке
class DetailIconTile extends StatelessWidget {
  final IconData icon;
  final double size;

  const DetailIconTile(this.icon, {super.key, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: AppColors.primaryText, size: size * 0.53),
    );
  }
}

/// Маленькая розовая кнопка «Записаться»
class BookChip extends StatelessWidget {
  final VoidCallback onPressed;

  const BookChip({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      child: const Text('Записаться'),
    );
  }
}

/// Круглая белая кнопка поверх фото
class RoundIconButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  const RoundIconButton({super.key, required this.child, required this.onTap, required this.size, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: const Color(0x332B1430),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tr(tooltip!), child: button);
  }
}

/// Плашка-«таблетка» (кредиты, часы работы, «На карте»)
class DetailPill extends StatelessWidget {
  final Widget child;
  final Color color;
  final Color? border;
  final double height;
  final VoidCallback? onTap;

  const DetailPill({
    super.key,
    required this.child,
    required this.color,
    this.border,
    this.height = 24,
    this.onTap,
  });

  /// Розовая ссылка-плашка: текст и стрелка
  factory DetailPill.link(String label, {required VoidCallback? onTap}) => DetailPill(
    color: AppColors.soft(const Color(0xFFFFEEF8)),
    border: AppColors.isDark ? null : const Color(0xFFFAD6EA),
    onTap: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.primaryText, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: AppColors.primaryText, size: 15),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
          border: border == null ? null : Border.all(color: border!, width: 0.8),
        ),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}

/// Полоса-«лист» под фото: содержимое страницы заходит на фото со скруглёнными углами
PreferredSize detailSheetEdge() => PreferredSize(
  preferredSize: const Size.fromHeight(22),
  child: Container(
    height: 22,
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
    ),
  ),
);

/// Нижняя панель страницы со скруглённым верхом и мягкой тенью
class DetailBottomBar extends StatelessWidget {
  final Widget child;

  const DetailBottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: const [BoxShadow(color: Color(0x122B1430), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}
