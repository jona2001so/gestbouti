import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/subscription_provider.dart';
import '../../services/backend_service.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/locale_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glassmorphism.dart';
import '../../utils/responsive.dart';
import '../../utils/country_codes.dart';
import '../../utils/thermal_ticket_utils.dart';
import '../../services/permission_service.dart';
import 'configuration_screen.dart';
import 'change_password_screen.dart';
import 'change_login_screen.dart';
import '../subscription/subscription_screen.dart';
import '../auth/login_screen.dart';
import '../landing/landing_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/terms_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final sync = context.watch<SyncProvider>();
    final auth = context.watch<AuthProvider>();
    final sub = context.watch<SubscriptionProvider>();
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: context.responsivePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('settings'), style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 24),
            GlassCard(
              glowOpacity: 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('general'),
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _settingItem(
                    context,
                    Icons.store_rounded,
                    context.tr('company_name'),
                    settings.companyName,
                    onTap: () => _editCompanyName(context, settings),
                    theme: theme,
                  ),
                  _divider(theme),
                  _logoItem(context, settings, theme),
                  _divider(theme),
                  _settingItem(
                    context,
                    Icons.language_rounded,
                    context.tr('language'),
                    context.watch<LocaleProvider>().locale.languageCode == 'en'
                        ? 'English'
                        : 'Français',
                    onTap: () => _showLanguagePicker(context),
                    theme: theme,
                  ),
                  _divider(theme),
                  _settingItem(
                    context,
                    Icons.attach_money_rounded,
                    'Devise',
                    'FCFA',
                    theme: theme,
                  ),
                  _divider(theme),
                  _settingItem(
                    context,
                    Icons.calendar_today_rounded,
                    'Format de date',
                    'DD/MM/YYYY',
                    theme: theme,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (sub.canAccess('cloud_backup'))
              GlassCard(
                glowOpacity: 0.03,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Serveur & synchronisation',
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _syncStatusItem(context, sync, theme),
                  if (sync.lastSyncAt != null) ...[
                    _divider(theme),
                    _settingItem(
                      context,
                      Icons.schedule_rounded,
                      'Dernière synchronisation',
                      _formatDate(sync.lastSyncAt!),
                      theme: theme,
                    ),
                  ],
                  _divider(theme),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: sync.status == SyncStatus.syncing
                            ? null
                            : () => _handleSyncNow(context, auth, sync),
                        icon: sync.status == SyncStatus.syncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync_rounded),
                        label: const Text('Synchroniser maintenant'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (sub.canAccess('cloud_backup'))
              GlassCard(
                glowOpacity: 0.03,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Configuration',
                      style: TextStyle(
                        fontSize: context.fontSizeLg,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.store_rounded,
                            size: context.iconMd,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  auth.config.configured
                                      ? auth.config.storeName
                                      : 'Non configurée',
                                  style: TextStyle(
                                    fontSize: context.fontSizeMd,
                                    color: onSurface,
                                  ),
                                ),
                                Text(
                                  auth.config.configured
                                      ? 'Boutique connectée'
                                      : 'Activez la sauvegarde cloud',
                                  style: TextStyle(
                                    fontSize: context.fontSizeSm,
                                    color: onSurfaceDim,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (auth.config.configured)
                            Icon(
                              Icons.check_circle_rounded,
                              color: Colors.green,
                              size: context.iconMd,
                            )
                          else
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.orange,
                            ),
                        ],
                      ),
                    ),
                    _divider(theme),
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ConfigurationScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.settings_rounded),
                          label: Text(
                            auth.config.configured
                                ? 'Gérer la configuration'
                                : 'Configurer la boutique',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (auth.isLoggedIn)
              GlassCard(
                glowOpacity: 0.03,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Compte',
                      style: TextStyle(
                        fontSize: context.fontSizeLg,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _settingItem(
                      context,
                      Icons.person_rounded,
                      'Connecté en tant que',
                      auth.currentLogin,
                      theme: theme,
                    ),
                    if (auth.config.displayId.isNotEmpty) ...[
                      _divider(theme),
                      _settingItem(
                        context,
                        Icons.tag_rounded,
                        'Identifiant boutique',
                        auth.config.displayId,
                        theme: theme,
                        trailing: IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: auth.config.displayId));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('ID ${auth.config.displayId} copié'),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    _divider(theme),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute(
                                  builder: (_) => const ChangePasswordScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.password_rounded),
                            label: const Text('Changer le mot de passe'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _divider(theme),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ChangeLoginScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.badge_outlined),
                          label: const Text('Changer le login'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _divider(theme),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _confirmLogout(context),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Se déconnecter'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            GlassCard(
              glowOpacity: 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Abonnement',
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _settingItem(
                    context,
                    Icons.subscriptions_rounded,
                    'Plan actuel',
                    context.watch<SubscriptionProvider>().planLabel,
                    theme: theme,
                  ),
                  _divider(theme),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SubscriptionScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.upgrade_rounded),
                        label: const Text('Gérer l\'abonnement'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              glowOpacity: 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notifications',
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _switchItem(
                    context,
                    'Alerte stock faible',
                    'Recevoir une notification quand le stock est bas',
                    true,
                    theme,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              glowOpacity: 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Impression',
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _settingItem(
                    context,
                    Icons.receipt_rounded,
                    'Type de facture',
                    settings.invoiceType.label,
                    onTap: () => _showInvoiceTypePicker(context, settings),
                    theme: theme,
                  ),
                  _divider(theme),
                  _commentItem(context, settings, theme),
                  _divider(theme),
                  if (settings.invoiceType == InvoiceType.ticket58 || settings.invoiceType == InvoiceType.ticket80) ...[
                    _settingItem(
                      context,
                      Icons.print_rounded,
                      'Format du ticket',
                      settings.ticketWidth == TicketWidth.mm80 ? '80mm' : '58mm',
                      onTap: () => _showTicketWidthPicker(context, settings),
                      theme: theme,
                    ),
                    _divider(theme),
                    _printerStatusItem(context, settings, theme),
                    _divider(theme),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _scanPrinters(context, settings),
                          icon: const Icon(Icons.bluetooth_searching_rounded),
                          label: const Text('Scanner les imprimantes'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _divider(theme),
                    _switchSettingItem(
                      context,
                      'Impression auto',
                      'Imprimer automatiquement après chaque vente',
                      settings.autoPrint,
                      (v) => settings.setAutoPrint(v),
                      theme,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              glowOpacity: 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'À propos',
                    style: TextStyle(
                      fontSize: context.fontSizeLg,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _settingItem(
                    context,
                    Icons.info_outline_rounded,
                    'Version',
                    '1.0.0',
                    theme: theme,
                  ),
                  _divider(theme),
                  _settingItem(
                    context,
                    Icons.privacy_tip_rounded,
                    'Politique de confidentialité',
                    '',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    ),
                    theme: theme,
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: context.iconMd,
                      color: onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  _divider(theme),
                  _settingItem(
                    context,
                    Icons.description_outlined,
                    'Conditions d\'utilisation',
                    '',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TermsScreen(),
                      ),
                    ),
                    theme: theme,
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: context.iconMd,
                      color: onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  _divider(theme),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _confirmBackToLanding(context),
                        icon: const Icon(Icons.language_rounded),
                        label: const Text('Revenir à la page d\'accueil web'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year} ${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<bool> _confirmLeave(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Non'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await _confirmLeave(
      context,
      title: 'Se déconnecter',
      message: 'Voulez-vous vraiment vous déconnecter ?',
    );
    if (!ok || !context.mounted) return;
    await auth.logout();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _confirmBackToLanding(BuildContext context) async {
    final ok = await _confirmLeave(
      context,
      title: 'Accueil web',
      message: 'Voulez-vous vraiment revenir à la page d\'accueil ?',
    );
    if (!ok || !context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LandingScreen(),
      ),
      (route) => false,
    );
  }

  void _showLanguagePicker(BuildContext context) {
    final localeProv = context.read<LocaleProvider>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(context.tr('language')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.check, color: Colors.transparent),
              title: const Text('Français'),
              trailing: localeProv.locale.languageCode == 'fr'
                  ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
                  : null,
              onTap: () {
                localeProv.setLocale(const Locale('fr'));
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(Icons.check, color: Colors.transparent),
              title: const Text('English'),
              trailing: localeProv.locale.languageCode == 'en'
                  ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
                  : null,
              onTap: () {
                localeProv.setLocale(const Locale('en'));
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _logoItem(BuildContext context, SettingsProvider settings, ThemeData theme) {
    final onSurface = theme.colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _showLogoOptions(context, settings),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            _buildLogoPreview(settings),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Logo',
                    style: TextStyle(fontSize: context.fontSizeMd, color: onSurface),
                  ),
                  Text(
                    settings.logoBase64 != null ? 'Logo défini' : 'Aucun logo',
                    style: TextStyle(
                      fontSize: context.fontSizeSm,
                      color: onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            if (settings.logoBase64 != null)
              IconButton(
                icon: const Icon(Icons.delete_rounded, color: Colors.red, size: 20),
                onPressed: () => settings.removeLogo(),
              ),
            Icon(Icons.edit_rounded, size: context.iconSm, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

  Widget _commentItem(BuildContext context, SettingsProvider settings, ThemeData theme) {
    final comment = settings.ticketComment.trim();
    final preview = comment.isEmpty
        ? 'Aucun'
        : (comment.length > 20 ? '${comment.substring(0, 20)}…' : comment);
    return _settingItem(
      context,
      Icons.comment_rounded,
      'Commentaire ticket',
      preview,
      onTap: () => _editTicketComment(context, settings),
      theme: theme,
    );
  }

  void _editTicketComment(BuildContext context, SettingsProvider settings) {
    final controller = TextEditingController(text: settings.ticketComment);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Commentaire ticket'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          decoration: InputDecoration(
            hintText: SettingsProvider.defaultTicketComment,
            helperText: 'Affiché en bas de chaque facture, ticket et reçu imprimé.',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              settings.setTicketComment(controller.text);
              Navigator.pop(ctx);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoPreview(SettingsProvider settings) {
    if (settings.logoBase64 == null) {
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.primary, AppColors.dark]),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: Icon(Icons.image_rounded, color: Colors.white, size: 22),
        ),
      );
    }
    try {
      final bytes = base64Decode(settings.logoBase64!);
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          image: DecorationImage(image: MemoryImage(bytes), fit: BoxFit.contain),
        ),
      );
    } catch (_) {
      return const Icon(Icons.broken_image_rounded, size: 40, color: Colors.grey);
    }
  }

  void _showLogoOptions(BuildContext context, SettingsProvider settings) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
              title: const Text('Choisir une image'),
              onTap: () {
                Navigator.pop(ctx);
                settings.pickLogo();
              },
            ),
            if (settings.logoBase64 != null)
              ListTile(
                leading: const Icon(Icons.delete_rounded, color: Colors.red),
                title: const Text('Supprimer le logo', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  settings.removeLogo();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _editCompanyName(BuildContext context, SettingsProvider settings) {
    final controller = TextEditingController(text: settings.companyName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Nom de l\'entreprise'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Entrez le nom de l\'entreprise',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                settings.setCompanyName(controller.text.trim());
              }
              Navigator.pop(ctx);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Widget _syncStatusItem(
    BuildContext context,
    SyncProvider sync,
    ThemeData theme,
  ) {
    final onSurface = theme.colorScheme.onSurface;
    IconData icon;
    Color color;
    switch (sync.status) {
      case SyncStatus.syncing:
        icon = Icons.sync_rounded;
        color = AppColors.primary;
      case SyncStatus.completed:
        icon = Icons.cloud_done_rounded;
        color = Colors.green;
      case SyncStatus.error:
        icon = Icons.cloud_off_rounded;
        color = Colors.red;
      case SyncStatus.offline:
        icon = Icons.wifi_off_rounded;
        color = onSurface.withValues(alpha: 0.5);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: context.iconMd, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Statut',
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    color: onSurface,
                  ),
                ),
                Text(
                  sync.statusLabel,
                  style: TextStyle(fontSize: context.fontSizeSm, color: color),
                ),
                if (sync.lastError != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    sync.lastError!,
                    style: TextStyle(
                      fontSize: context.fontSizeSm,
                      color: AppColors.error,
                    ),
                  ),
                  if (sync.retryScheduled)
                    Text(
                      'Prochaine tentative automatique planifiée',
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingItem(
    BuildContext context,
    IconData icon,
    String title,
    String value, {
    VoidCallback? onTap,
    required ThemeData theme,
    Widget? trailing,
  }) {
    final onSurface = theme.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: context.iconMd,
              color: onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: context.fontSizeMd,
                  color: onSurface,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: context.fontSizeMd,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              trailing,
            ] else if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.edit_rounded,
                size: context.iconSm,
                color: AppColors.primary,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _switchItem(
    BuildContext context,
    String title,
    String subtitle,
    bool value,
    ThemeData theme,
  ) {
    final onSurface = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    color: onSurface,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeTrackColor: AppColors.primary,
            onChanged: (v) {},
          ),
        ],
      ),
    );
  }

  Widget _divider(ThemeData theme) {
    return Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.3));
  }

  Widget _printerStatusItem(BuildContext context, SettingsProvider settings, ThemeData theme) {
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(Icons.bluetooth_rounded, size: context.iconMd, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Imprimante', style: TextStyle(fontSize: context.fontSizeMd, color: onSurface)),
                Text(
                  settings.printerName ?? 'Aucune imprimante configurée',
                  style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showTicketWidthPicker(BuildContext context, SettingsProvider settings) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Format du ticket'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<TicketWidth>(
              title: const Text('80mm (Standard)'),
              subtitle: const Text('Ticket large, plus lisible'),
              value: TicketWidth.mm80,
              groupValue: settings.ticketWidth,
              onChanged: (v) {
                if (v != null) settings.setTicketWidth(v);
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<TicketWidth>(
              title: const Text('58mm (Compact)'),
              subtitle: const Text('Ticket étroit, économique'),
              value: TicketWidth.mm58,
              groupValue: settings.ticketWidth,
              onChanged: (v) {
                if (v != null) settings.setTicketWidth(v);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showInvoiceTypePicker(BuildContext context, SettingsProvider settings) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Type de facture'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: InvoiceType.values.map<Widget>((type) {
            final isSelected = settings.invoiceType == type;
            IconData iconData;
            switch (type) {
              case InvoiceType.ticket58:
                iconData = Icons.receipt_rounded;
                break;
              case InvoiceType.ticket80:
                iconData = Icons.receipt_rounded;
                break;
              case InvoiceType.factureA4:
                iconData = Icons.description_rounded;
                break;
            }
            return RadioListTile<InvoiceType>(
              secondary: Icon(iconData, color: isSelected ? AppColors.primary : null),
              title: Text(type.label),
              subtitle: Text(
                type == InvoiceType.ticket58 || type == InvoiceType.ticket80
                    ? 'Impression thermique Bluetooth'
                    : 'Impression papier standard (A5)',
                style: TextStyle(fontSize: 12),
              ),
              value: type,
              groupValue: settings.invoiceType,
              activeColor: AppColors.primary,
              onChanged: (v) {
                if (v != null) settings.setInvoiceType(v);
                Navigator.pop(ctx);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  Future<void> _scanPrinters(BuildContext context, SettingsProvider settings) async {
    try {
      // Demande l'autorisation Bluetooth (Android 12+ : SCAN/CONNECT).
      await PermissionService.ensureBluetooth();
      final permission = await ThermalTicketUtils.requestPermission();
      if (!permission) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Permission Bluetooth refusée. Activez-la dans les paramètres de votre appareil.'),
              duration: Duration(seconds: 4),
            ),
          );
        }
        return;
      }

      final enabled = await ThermalTicketUtils.isBluetoothEnabled();
      if (!enabled) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Activez le Bluetooth pour scanner les imprimantes.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      final devices = await ThermalTicketUtils.getPairedDevices();

      if (!context.mounted) return;

      if (devices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aucune imprimante Bluetooth trouvée. Appairez une imprimante dans les paramètres Bluetooth de votre appareil.'),
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }

      if (kIsWeb && devices.length == 1) {
        final device = devices.first;
        await settings.setPrinter(device.address, device.name);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Connecté à ${device.name}'),
              backgroundColor: AppColors.success,
            ),
          );
        }
        return;
      }

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Imprimantes disponibles'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (ctx, i) {
                final device = devices[i];
                final isSelected = device.address == settings.printerMacAddress;
                return ListTile(
                  leading: Icon(
                    Icons.print_rounded,
                    color: isSelected ? AppColors.primary : null,
                  ),
                  title: Text(device.name),
                  subtitle: Text(device.address),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle_rounded, color: AppColors.success)
                      : null,
                  onTap: () async {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Connexion en cours...')),
                    );
                    final connected = await ThermalTicketUtils.connect(device.address);
                    if (connected) {
                      await settings.setPrinter(device.address, device.name);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Connecté à ${device.name ?? "l\'imprimante"}'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      }
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Échec de connexion'),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Gère le bouton « Synchroniser maintenant ». Si l'utilisateur n'a pas de
  /// compte en ligne (ou que son compte est uniquement local), un popup
  /// propose de créer son compte en ligne puis synchronise ses données.
  Future<void> _handleSyncNow(
    BuildContext context,
    AuthProvider auth,
    SyncProvider sync,
  ) async {
    final hasLocal = auth.hasLocalData ||
        auth.config.configured ||
        auth.savedLogins.isNotEmpty;

    // Pas connecté : popup de création de compte s'il y a des données locales.
    if (!auth.isLoggedIn) {
      if (!hasLocal) {
        sync.triggerSync();
        return;
      }
      await _showSyncCreateAccountPopup(context, auth);
      return;
    }

    // Connecté : vérifier que le compte existe bien en ligne. S'il est
    // uniquement local (créé hors ligne), on propose sa mise en ligne.
    final existsOnline = await _storeExistsOnline(auth);
    if (existsOnline == false) {
      await _showSyncCreateAccountPopup(context, auth);
      return;
    }
    sync.triggerSync();
  }

  /// Vérifie si le compte courant existe sur le serveur.
  /// true = existe, false = n'existe pas, null = indéterminé (réseau).
  Future<bool?> _storeExistsOnline(AuthProvider auth) async {
    final storeId = auth.config.storeId;
    if (storeId.isEmpty) return false;
    try {
      final store = await BackendService.getOne('stores', storeId);
      return store != null;
    } on BackendException catch (e) {
      return e.statusCode == 404 ? false : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _showSyncCreateAccountPopup(
    BuildContext context,
    AuthProvider auth,
  ) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _SyncCreateAccountDialog(
        prefillLogin: auth.config.adminLogin,
        prefillPassword: auth.config.adminPassword,
        prefillName: auth.config.storeName,
        prefillEmail: auth.config.email,
      ),
    );
  }

  Widget _switchSettingItem(
    BuildContext context,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
    ThemeData theme,
  ) {
    final onSurface = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: context.fontSizeMd, color: onSurface),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: context.fontSizeSm, color: onSurface.withValues(alpha: 0.6)),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeTrackColor: AppColors.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// Popup de création du compte en ligne depuis les paramètres, quand
/// l'utilisateur possède des données locales sans compte en ligne.
/// Après création, la connexion adopte et synchronise automatiquement
/// les données locales sur le compte en ligne.
class _SyncCreateAccountDialog extends StatefulWidget {
  final String? prefillLogin;
  final String? prefillPassword;
  final String? prefillName;
  final String? prefillEmail;

  const _SyncCreateAccountDialog({
    this.prefillLogin,
    this.prefillPassword,
    this.prefillName,
    this.prefillEmail,
  });

  @override
  State<_SyncCreateAccountDialog> createState() =>
      _SyncCreateAccountDialogState();
}

class _SyncCreateAccountDialogState extends State<_SyncCreateAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _loginCtrl =
      TextEditingController(text: widget.prefillLogin ?? '');
  late final TextEditingController _passwordCtrl =
      TextEditingController(text: widget.prefillPassword ?? '');
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.prefillName ?? '');
  late final TextEditingController _emailCtrl =
      TextEditingController(text: widget.prefillEmail ?? '');
  final TextEditingController _phoneCtrl = TextEditingController();
  CountryCode _selectedCountry = countryCodes.first;
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    final selected = await showModalBottomSheet<CountryCode>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Choisissez le pays',
                style: TextStyle(
                  fontSize: context.fontSizeMd,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(ctx).colorScheme.onSurface,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: countryCodes.length,
                itemBuilder: (ctx, i) {
                  final c = countryCodes[i];
                  final isSelected = c.dialCode == _selectedCountry.dialCode &&
                      c.name == _selectedCountry.name;
                  return ListTile(
                    leading: Text(c.flag, style: const TextStyle(fontSize: 24)),
                    title: Text(c.name),
                    trailing: Text(
                      c.dialCode,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    selected: isSelected,
                    selectedTileColor:
                        AppColors.primary.withValues(alpha: 0.08),
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _selectedCountry = selected);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final login = _loginCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phoneNumber = _phoneCtrl.text.trim();
    if (phoneNumber.isEmpty || !RegExp(r'^\d{6,15}$').hasMatch(phoneNumber)) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Numéro de téléphone invalide (6 à 15 chiffres)'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final phone = _selectedCountry.dialCode + phoneNumber;

    setState(() => _loading = true);
    final auth = context.read<AuthProvider>();

    final err = await auth.configureStore(
      name,
      login,
      password,
      email: email,
      phone: phone,
    );
    if (err == null || !err.startsWith('ID:')) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Erreur lors de la création du compte'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Compte créé : la connexion adopte les données locales orphelines et
    // les synchronise automatiquement vers le compte en ligne.
    final loginErr = await auth.login(login, password);
    if (!mounted) return;
    setState(() => _loading = false);
    if (loginErr != null) {
      Navigator.pop(context, false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Compte créé. Connectez-vous : $loginErr'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Créer votre compte en ligne'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Vos données locales seront enregistrées sur votre compte en ligne '
                'et synchronisées pour être retrouvées partout.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _loginCtrl,
                decoration: InputDecoration(
                  labelText: 'Login',
                  prefixIcon: const Icon(Icons.person_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Le login est requis';
                  if (v.trim().length < 3) return 'Minimum 3 caractères';
                  if (v.trim().contains(' ')) return 'Pas d\'espaces autorisés';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  prefixIcon: const Icon(Icons.lock_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Le mot de passe est requis';
                  if (v.length < 4) return 'Minimum 4 caractères';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Nom de la boutique',
                  prefixIcon: const Icon(Icons.store_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Le nom de la boutique est requis';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                decoration: InputDecoration(
                  labelText: 'Email de récupération',
                  prefixIcon: const Icon(Icons.email_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'L\'email est requis';
                  if (!v.contains('@')) return 'Email invalide';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  InkWell(
                    onTap: _loading ? null : _pickCountry,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 16),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Theme.of(context).dividerColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_selectedCountry.flag,
                              style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: 6),
                          Text(
                            _selectedCountry.dialCode,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Numéro de téléphone',
                        prefixIcon: const Icon(Icons.phone_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Créer et synchroniser'),
        ),
      ],
    );
  }
}


