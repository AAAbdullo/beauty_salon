import 'package:flutter/material.dart' hide Text;
import '../../l10n/app_text.dart';
import '../../theme/app_theme.dart';

/// Плашка-«таблетка» карточек салона в стиле Aphra: часы работы (мятная) и цена (розовая)
class InfoChip extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  final bool bold;

  const InfoChip({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.bold = false,
  });

  /// Часы работы / ближайшее время: мятная
  factory InfoChip.hours(String label) => InfoChip(
    label: label,
    background: AppColors.isDark ? AppColors.darkSuccessBg : const Color(0xFFDFF4EF),
    foreground: AppColors.isDark ? AppColors.darkSuccessText : const Color(0xFF1F9D80),
  );

  /// Цена: розовая, жирная
  factory InfoChip.price(String label) => InfoChip(
    label: label,
    background: AppColors.isDark ? AppColors.darkPrimaryTint : const Color(0xFFFCE4EF),
    foreground: AppColors.primaryText,
    bold: true,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foreground,
            fontSize: bold ? 12 : 11,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Белая плашка рейтинга со звездой — поверх фото салона
class RatingPill extends StatelessWidget {
  final double rating;

  const RatingPill({super.key, required this.rating});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 21,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 13),
          const SizedBox(width: 3),
          Text(
            '$rating',
            style: const TextStyle(color: Color(0xFF2F2F33), fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
