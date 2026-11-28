import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import '../../core/l10n/app_locale.dart';
import '../../core/l10n/app_text.dart';
import '../../core/theme/app_theme.dart';

/// Общие элементы экранов входа и регистрации в стиле Aphra (`phone_auth_page.dart`, `auth_header.dart`).

/// Горизонтальный отступ экранов входа
const authScreenPadding = 24.0;

TextStyle get authTitleStyle =>
    TextStyle(color: AppColors.ink, fontSize: 31, height: 1.12, fontWeight: FontWeight.w800, letterSpacing: -.7);

TextStyle get authSubtitleStyle => TextStyle(color: AppColors.muted, fontSize: 16, height: 1.45);

TextStyle get authLabelStyle => TextStyle(color: AppColors.muted, fontSize: 13);

TextStyle get authErrorStyle => const TextStyle(color: AppColors.error, fontSize: 12);

/// Белая плашка с тонкой рамкой: поле телефона и ячейки SMS-кода
BoxDecoration get authBoxDecoration => BoxDecoration(
  color: AppColors.surface,
  border: Border.all(color: AppColors.line),
  borderRadius: BorderRadius.circular(17),
);

OutlineInputBorder _outline(Color color) => OutlineInputBorder(
  borderSide: BorderSide(color: color),
  borderRadius: const BorderRadius.all(Radius.circular(14)),
);

/// Круглая белая кнопка «назад» с мягкой тенью
class AuthBackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const AuthBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        boxShadow: AppColors.isDark ? null : const [BoxShadow(color: Color(0x10000000), blurRadius: 14)],
      ),
      child: IconButton(
        onPressed: onPressed,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: Icon(Icons.chevron_left, size: 30, color: AppColors.ink),
      ),
    );
  }
}

/// Прогресс шагов: точки, соединённые линиями; текущая точка крупнее
class AuthStepDots extends StatelessWidget {
  /// Текущий шаг, начиная с 1
  final int step;
  final int total;

  const AuthStepDots({super.key, required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    final inactive = AppColors.isDark ? AppColors.darkLine : const Color(0xFFF0E8ED);
    return Semantics(
      label: tr('Шаг $step из $total'),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 52.0 * total,
          child: Row(
            children: List.generate(total * 2 - 1, (index) {
              if (index.isOdd) {
                final active = index ~/ 2 + 1 < step;
                return Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 3,
                    color: active ? AppColors.primary : inactive,
                  ),
                );
              }
              final dot = index ~/ 2 + 1;
              final current = dot == step;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: current ? 16 : 10,
                height: current ? 16 : 10,
                decoration: BoxDecoration(
                  color: dot <= step ? AppColors.primary : inactive,
                  shape: BoxShape.circle,
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// Поле с подписью сверху: белое, с тонкой рамкой; в фокусе рамка розовая
class AuthField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hintText;
  final Widget? suffixIcon;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool obscureText;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.suffixIcon,
    this.readOnly = false,
    this.onTap,
    this.obscureText = false,
    this.textInputAction,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: authLabelStyle),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          readOnly: readOnly,
          onTap: onTap,
          obscureText: obscureText,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          textCapitalization: textCapitalization,
          autofillHints: autofillHints,
          inputFormatters: inputFormatters,
          style: TextStyle(color: AppColors.ink, fontSize: 16),
          decoration: InputDecoration(
            hintText: hintText == null ? null : tr(hintText!),
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            suffixIcon: suffixIcon,
            border: _outline(AppColors.line),
            enabledBorder: _outline(AppColors.line),
            focusedBorder: _outline(AppColors.primary),
          ),
        ),
      ],
    );
  }
}

/// Кнопка выбора с контуром (пол, быстрый выбор аккаунта); выбранная — розовая
class AuthChoiceButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const AuthChoiceButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        foregroundColor: selected ? AppColors.primaryText : AppColors.ink,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: selected ? AppColors.primary : AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Квадратная белая кнопка входа через соцсеть: только значок, название — в подсказке
class AuthSocialButton extends StatelessWidget {
  final String label;
  final Widget child;
  final VoidCallback onTap;

  const AuthSocialButton({super.key, required this.label, required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: AppColors.isDark ? null : const [BoxShadow(color: Color(0x09000000), blurRadius: 14)],
          ),
          child: Material(
            color: AppColors.surface,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(height: 64, child: Center(child: child)),
            ),
          ),
        ),
      ),
    );
  }
}
