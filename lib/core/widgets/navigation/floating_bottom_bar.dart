import 'package:flutter/material.dart' hide Text;
import '../../l10n/app_text.dart';
import '../../theme/app_theme.dart';
import '../layout/fixed_height_box.dart';
import '../../l10n/app_locale.dart';

/// Плавающее нижнее меню в стиле Aphra: белая «таблетка» с тонкой рамкой и мягкой тенью;
/// активный пункт — розовый кружок с белой иконкой и мягким свечением вокруг.
/// Используется как `Scaffold.bottomNavigationBar`: тело экрана заканчивается над баром,
/// поэтому экранам не нужны ручные нижние отступы под него.
class FloatingBottomBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<FloatingBarItem> items;

  const FloatingBottomBar({super.key, required this.currentIndex, required this.onTap, required this.items});

  /// Цвет «подложки» бара — совпадает с фоном экрана ([AppGradients.page]),
  /// чтобы бар визуально продолжал экран, а не лежал поверх контента.
  static Color get backgroundColor => AppColors.barBackground;

  static Color get _border => AppColors.isDark ? AppColors.darkLine : const Color(0xFFF0EEF3);
  static Color get _inactive => AppColors.isDark ? AppColors.darkMuted : const Color(0xFF6E6E78);

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: fixedHeightMaxTextScale, child: _buildBar(context));

  Widget _buildBar(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: backgroundColor),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Container(
            height: 66, // как в Aphra: пункт 52 + отступы 6 + рамка
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(999),
              boxShadow: AppColors.isDark
                  ? null
                  : const [BoxShadow(color: Color(0x142B1430), blurRadius: 24, offset: Offset(0, 8))],
            ),
            child: Row(
              children: List.generate(items.length, (index) {
                final item = items[index];
                final isSelected = index == currentIndex;

                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: tr(item.label),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(index),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          gradient: isSelected
                              ? RadialGradient(
                                  radius: 0.75,
                                  colors: [AppColors.primaryTint, AppColors.primaryTint.withValues(alpha: 0)],
                                )
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected ? AppColors.primary : Colors.transparent,
                              ),
                              child: Icon(
                                isSelected ? item.selectedIcon : item.icon,
                                size: isSelected ? 18 : 23,
                                color: isSelected ? Colors.white : AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                color: isSelected ? AppColors.primaryText : _inactive,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class FloatingBarItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const FloatingBarItem({required this.icon, required this.selectedIcon, required this.label});
}
