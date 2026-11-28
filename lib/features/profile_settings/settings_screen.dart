import '../../core/data/app_scope.dart';
import '../../core/data/repository_exception.dart';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/l10n/app_locale.dart';
import '../../core/theme/app_appearance.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/sheets/language_picker.dart';
import '../../core/widgets/avatars/avatar_image.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import 'profile_sheets.dart';

/// Настройки аккаунта и приложения (общие для клиента и мастера)
class SettingsScreen extends StatefulWidget {
  final bool isMaster;
  final VoidCallback onBack;
  final VoidCallback onLogout;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenCredits;

  const SettingsScreen({
    super.key,
    this.isMaster = false,
    required this.onBack,
    required this.onLogout,
    this.onOpenNotifications,
    this.onOpenCredits,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _appState = AppScope.read(context).appState;

  @override
  void initState() {
    super.initState();
    _appState.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    super.dispose();
  }

  // Переключатель меняется сразу; пока сервер не ответил, показываем выбранное значение
  bool? _promoPending;
  bool? _newsPending;

  Future<void> _setNotifications({bool? promo, bool? news}) async {
    setState(() {
      if (promo != null) _promoPending = promo;
      if (news != null) _newsPending = news;
    });
    try {
      await AppScope.read(context).profile.updateNotificationSettings(promo: promo, news: news);
    } on RepositoryException catch (e) {
      if (mounted) showAppSnack(context, e.message);
    } finally {
      if (mounted) {
        setState(() {
          if (promo != null) _promoPending = null;
          if (news != null) _newsPending = null;
        });
      }
    }
  }

  void _pickLanguage() => showLanguagePicker(context);

  String get _languageLabel => languageLabel(AppLocale.instance.language);

  void _pickTheme() {
    const options = [(ThemeMode.system, 'Как в системе'), (ThemeMode.light, 'Светлая'), (ThemeMode.dark, 'Тёмная')];
    showAppSheet<void>(
      context: context,
      title: 'Тема оформления',
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        children: options
            .map(
              (o) => ListTile(
                title: Text(o.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: AppAppearance.instance.mode == o.$1 ? Icon(Icons.check, color: AppColors.primary) : null,
                onTap: () {
                  AppAppearance.instance.setMode(o.$1);
                  setState(() {});
                  Navigator.pop(ctx);
                },
              ),
            )
            .toList(),
      ),
    );
  }

  String get _themeLabel => switch (AppAppearance.instance.mode) {
    ThemeMode.system => 'Как в системе',
    ThemeMode.light => 'Светлая',
    ThemeMode.dark => 'Тёмная',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.isDark ? AppColors.canvas : const Color(0xFFFFF7FB),
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: Stack(
          children: [
            // Мягкие розовые свечения, как в Aphra (в тёмной теме их нет)
            if (!AppColors.isDark) ...[
              const Positioned(right: -50, top: 25, child: _PinkGlow(size: 210)),
              const Positioned(left: -80, top: 420, child: _PinkGlow(size: 190)),
            ],
            SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: AppColors.surface,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: widget.onBack,
                        child: SizedBox.square(
                          dimension: 48,
                          child: Icon(Icons.arrow_back_rounded, size: 25, color: AppColors.ink),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Настройки', style: TextStyle(fontSize: 31, height: 1.1, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    _buildUserSummary(),
                    const SizedBox(height: 22),
                    if (!widget.isMaster) ...[
                      _buildSectionTitle('Аккаунт'),
                      const SizedBox(height: 8),
                      _buildAccountSection(),
                      const SizedBox(height: 22),
                    ],
                    _buildSectionTitle('Настройки приложения'),
                    const SizedBox(height: 8),
                    _buildAppSettingsSection(),
                    const SizedBox(height: 22),
                    _buildSectionTitle('Поддержка'),
                    const SizedBox(height: 8),
                    _buildSupportSection(),
                    const SizedBox(height: 22),
                    _buildLogoutButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(title, style: TextStyle(fontSize: 15, color: AppColors.muted)),
    );
  }

  /// Белая группа строк со скруглением 24
  Widget _group(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: AppColors.isDark ? 1 : .92),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildUserSummary() {
    final name = widget.isMaster ? _appState.masterName : _appState.clientName;
    final subtitle = widget.isMaster ? 'Мастер · ${_appState.masterSalon}' : _appState.clientPhone;
    final avatar = widget.isMaster ? _appState.masterAvatar : _appState.clientAvatar;

    return Material(
      color: AppColors.surface.withValues(alpha: AppColors.isDark ? 1 : .92),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: widget.isMaster ? null : () => ProfileSheets.editProfile(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primaryTint),
                child: ClipOval(
                  child: Image(
                    image: avatarProvider(avatar),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.person, color: AppColors.primary, size: 40),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontSize: 14, color: AppColors.muted)),
                    if (!widget.isMaster) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Тариф ${_appState.subscriptionPlan}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryText),
                      ),
                    ],
                  ],
                ),
              ),
              if (!widget.isMaster) Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountSection() {
    return _group([
      _buildListTile(
        Icons.person_outline_rounded,
        'Личные данные',
        () => ProfileSheets.editProfile(context),
        last: widget.onOpenNotifications == null && widget.onOpenCredits == null,
      ),
      if (widget.onOpenNotifications != null)
        _buildListTile(
          Icons.notifications_none_rounded,
          'Уведомления',
          widget.onOpenNotifications!,
          last: widget.onOpenCredits == null,
        ),
      if (widget.onOpenCredits != null)
        _buildListTile(Icons.credit_card_rounded, 'Абонемент и оплата', widget.onOpenCredits!, last: true),
    ]);
  }

  Widget _buildAppSettingsSection() {
    return _group([
      _buildListTile(Icons.language_rounded, 'Язык приложения', _pickLanguage, value: _languageLabel),
      _buildListTile(Icons.dark_mode_outlined, 'Тема оформления', _pickTheme, value: _themeLabel),
      _buildSwitchTile(
        Icons.notifications_none_rounded,
        'Акции и специальные предложения',
        _promoPending ?? _appState.promoNotificationsEnabled,
        (v) => _setNotifications(promo: v),
      ),
      _buildSwitchTile(
        Icons.mail_outline_rounded,
        'Полезные советы и новости',
        _newsPending ?? _appState.newsNotificationsEnabled,
        (v) => _setNotifications(news: v),
      ),
      _buildSwitchTile(
        Icons.near_me_outlined,
        'Показывать салоны рядом со мной',
        _appState.useLocationEnabled,
        (v) => _appState.useLocationEnabled = v, // настройка устройства: на сервер не уходит
        last: true,
      ),
    ]);
  }

  Widget _buildSupportSection() {
    return _group([
      _buildListTile(Icons.help_outline_rounded, 'Часто задаваемые вопросы', () => ProfileSheets.faq(context)),
      _buildListTile(Icons.chat_bubble_outline_rounded, 'Связаться с нами', () => ProfileSheets.support(context)),
      _buildListTile(Icons.gpp_good_outlined, 'Правовая информация', () => ProfileSheets.legal(context), last: true),
    ]);
  }

  Widget _divider() => Divider(height: 1, indent: 40, color: AppColors.isDark ? AppColors.line : const Color(0xFFEDE8EB));

  /// Строка-переход: значок, название, значение справа и стрелка; под строкой — разделитель (кроме последней)
  Widget _buildListTile(IconData icon, String title, VoidCallback onTap, {String? value, bool last = false}) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Row(
              children: [
                Icon(icon, size: 24, color: AppColors.ink),
                const SizedBox(width: 16),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 15))),
                if (value != null) ...[
                  Text(value, style: TextStyle(fontSize: 14, color: AppColors.muted)),
                  const SizedBox(width: 4),
                ],
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
        if (!last) _divider(),
      ],
    );
  }

  /// Строка с переключателем
  Widget _buildSwitchTile(
    IconData icon,
    String title,
    bool value,
    ValueChanged<bool>? onChanged, {
    String? hint,
    bool last = false,
  }) {
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Row(
            children: [
              Icon(icon, size: 24, color: onChanged == null ? AppColors.muted : AppColors.ink),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, color: onChanged == null ? AppColors.muted : AppColors.ink),
                    ),
                    if (hint != null) Text(hint, style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
        if (!last) _divider(),
      ],
    );
  }

  Widget _buildLogoutButton() {
    return SizedBox(
      height: 58,
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => ProfileSheets.confirmLogout(context, widget.onLogout),
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Выйти из аккаунта'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.isDark ? AppColors.primaryText : const Color(0xFFFF2D85),
          backgroundColor: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFEDF5),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Мягкое розовое свечение фона
class _PinkGlow extends StatelessWidget {
  final double size;

  const _PinkGlow({required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0x26FF6EB6), Color(0x00FFF7FB)]),
        ),
      ),
    );
  }
}
