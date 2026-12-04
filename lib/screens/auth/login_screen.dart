import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/store_config.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/responsive.dart';
import '../home_screen.dart';
import '../settings/configuration_screen.dart';
import 'forgot_password_screen.dart';
import 'store_picker_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool showLoginForm;
  const LoginScreen({super.key, this.showLoginForm = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  late bool _showLogin = widget.showLoginForm;
  bool _loading = false;
  String? _loadingStoreId;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _openCreateAccount() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConfigurationScreen()),
    );
  }

  void _showNoInternetDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 48, color: Colors.orange.shade700),
            const SizedBox(height: 16),
            const Text(
              'Aucune connexion internet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'La connexion à un compte existant nécessite une connexion internet.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showCreateAccountDialog({String prefillLogin = '', String prefillPassword = ''}) {
    final _loginCtrl = TextEditingController(text: prefillLogin);
    final _passwordCtrl = TextEditingController(text: prefillPassword);
    final _nameCtrl = TextEditingController();
    final _emailCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouveau compte'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _loginCtrl,
                decoration: const InputDecoration(labelText: 'Login'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Le login est requis';
                  if (v.trim().length < 3) return 'Minimum 3 caractères';
                  if (v.trim().contains(' ')) return 'Pas d\'espaces autorisés';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Le mot de passe est requis';
                  if (v.length < 4) return 'Minimum 4 caractères';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'L\'email est requis';
                  if (!v.contains('@')) return 'Email invalide';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom de la boutique'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Le nom de la boutique est requis';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final login = _loginCtrl.text.trim();
              final password = _passwordCtrl.text.trim();
              final name = _nameCtrl.text.trim();
              final email = _emailCtrl.text.trim();

              if (login.isNotEmpty && password.isNotEmpty && name.isNotEmpty) {
                Navigator.pop(ctx);
                // Appeler le backend pour créer le compte
                final auth = context.read<AuthProvider>();
                final err = await auth.configureStore(
                  name,
                  login,
                  password,
                  email: email.isNotEmpty ? email : '',
                );
                if (err == null || !err.startsWith('ID:')) {
                  if (mounted) _showMessage(err ?? 'Erreur lors de la création', isError: true);
                  return;
                }
                // Compte créé - connexion automatique
                final loginErr = await auth.login(login, password);
                if (loginErr != null) {
                  if (mounted) _showMessage('Compte créé. Connectez-vous : $loginErr', isError: true);
                  return;
                }
                if (mounted) {
                  _showMessage('Compte créé avec succès !');
                }
                if (mounted) {
                  if (auth.hasMultipleStores) {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const StorePickerScreen()),
                      (route) => false,
                    );
                  } else {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const HomeScreen()),
                      (route) => false,
                    );
                  }
                }
              } else {
                _showMessage('Tous les champs sont requis');
              }
            },
            child: Text('Créer'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  void _showRecoveryResultDialog(Map<String, dynamic> data) {
    final login = data['login'] ?? '';
    final storeName = data['storeName'] ?? '';
    final tempPassword = data['temporaryPassword'] ?? '';
    final role = data['role'] ?? 'admin';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mot de passe réinitialisé'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              storeName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              role == 'admin' ? 'Compte administrateur' : 'Compte secrétaire',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            Text('Login: $login', style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 16),
            const Text(
              'Mot de passe temporaire :',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                tempPassword,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Utilisez ce mot de passe pour vous connecter, puis changez-le.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _doLogin() async {
    if (!_formKey.currentState!.validate()) return;
    final login = _loginCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    final err = await auth.login(login, password);
    if (!mounted) return;
    setState(() {
      _loading = false;
    });
    if (err != null && err == 'NO_INTERNET') {
      if (!mounted) return;
      setState(() => _loading = false);
      _showNoInternetDialog();
    } else if (err != null) {
      // Identifiants incorrects ou compte introuvable : simple message,
      // sans popup de création.
      setState(() {
        _loading = false;
        _error = err == 'COUNT_NOT_EXISTS'
            ? 'Login ou mot de passe incorrect'
            : err;
      });
    } else if (auth.hasMultipleStores) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const StorePickerScreen()),
        (route) => false,
      );
    } else {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _onSavedStoreTap(StoreConfig store) async {
    final auth = context.read<AuthProvider>();
    setState(() => _loadingStoreId = store.storeId);
    final err = await auth.login(store.adminLogin, store.adminPassword);
    if (!mounted) return;
    setState(() => _loadingStoreId = null);

    if (err != null) {
      if (err == 'NO_INTERNET') {
        _showNoInternetDialog();
      } else if (err == 'COUNT_NOT_EXISTS') {
        // Compte uniquement local : imposer la création du compte en ligne
        // (pré-rempli). On NE supprime PAS la carte : les données locales
        // seront transférées vers le nouveau compte à la connexion.
        _showCreateAccountDialog(
          prefillLogin: store.adminLogin,
          prefillPassword: store.adminPassword,
        );
      } else {
        auth.removeSavedLogin(store.storeId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(err),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
      return;
    }

    if (auth.availableStores.length > 1) {
      final target = auth.availableStores.firstWhere(
        (s) => s.storeId == store.storeId,
        orElse: () => auth.availableStores.first,
      );
      await auth.selectStore(target);
    }

    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/bt.png',
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Gest-Boutique',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Gestion professionnelle de boutique',
                style: TextStyle(
                  fontSize: context.fontSizeSm,
                  color: onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 48),
              if (!_showLogin && auth.savedLogins.isNotEmpty) ...[
                ...auth.savedLogins.map((store) => _savedStoreCard(store)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () => setState(() {
                      _showLogin = true;
                      _error = null;
                    }),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text(
                      'Nouvelle connexion',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ] else if (!_showLogin) ...[
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () => setState(() => _showLogin = true),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text(
                      'Se connecter',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
              if (!_showLogin && !auth.hasLocalData && !auth.justLoggedOut) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pushReplacementNamed(context, '/home'),
                    icon: const Icon(Icons.person_outline_rounded),
                    label: const Text(
                      'Continuer',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: onSurface,
                      side: BorderSide(color: onSurface.withValues(alpha: 0.3)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
              if (!_showLogin) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _openCreateAccount,
                  child: const Text('Pas encore de compte ? Créer un compte'),
                ),
              ],
              if (_showLogin) ...[
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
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
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Mot de passe',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePassword
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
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
                        onFieldSubmitted: (_) => _doLogin(),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                        );
                      },
                      child: const Text(
                        'Mot de passe oublié ?',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _doLogin,
                    icon: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text(
                      'Connexion',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _openCreateAccount,
                  child: const Text('Pas encore de compte ? Créer un compte'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _savedStoreCard(StoreConfig store) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: (_loading || _loadingStoreId != null)
            ? null
            : () => _onSavedStoreTap(store),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.store_rounded,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.storeName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      store.adminLogin,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
              if (_loadingStoreId == store.storeId)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
