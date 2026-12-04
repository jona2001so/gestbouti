import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/subscription_plan.dart';
import '../../providers/auth_provider.dart';
import '../../providers/subscription_provider.dart';
import '../../theme/app_colors.dart';
import 'activation_code_screen.dart';

class SubscriptionScreen extends StatefulWidget {
  final SubscriptionPlan? initialPlan;
  const SubscriptionScreen({super.key, this.initialPlan});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  bool _isAnnual = false;

  @override
  Widget build(BuildContext context) {
    final subProv = context.watch<SubscriptionProvider>();
    final sub = subProv.subscription;
    final isActive = subProv.isActive;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Abonnement',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isActive) _buildActiveBanner(context, sub),
          if (!isActive && sub.isExpired)
            _buildExpiredBanner(context),
          const SizedBox(height: 16),
          _buildBillingToggle(),
          const SizedBox(height: 12),
          ...SubscriptionPlan.plans.map((plan) => _buildPlanCard(
                context,
                plan,
                subProv,
                sub,
                isActive,
              )),
          const SizedBox(height: 24),
          _buildCurrentPlanDetails(context, sub),
          const SizedBox(height: 24),
          _buildActivationCodeButton(context),
          const SizedBox(height: 24),
          _buildContactInfo(context),
        ],
      ),
    );
  }

  Widget _buildBillingToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isAnnual = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !_isAnnual ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Mensuel',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: !_isAnnual ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isAnnual = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _isAnnual ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '6 mois',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _isAnnual ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                    if (_isAnnual)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF66BB6A),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('1 mois offert',
                            style: TextStyle(
                                fontSize: 9,
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveBanner(BuildContext context, Subscription sub) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded,
              color: AppColors.success, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Abonnement actif',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 2),
                Text(
                  'Expire le ${sub.formattedExpiry}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (sub.isExpiringSoon)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${sub.daysRemaining} jrs',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warning)),
            ),
        ],
      ),
    );
  }

  Widget _buildExpiredBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: AppColors.error, size: 28),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Votre abonnement a expiré. Choisissez un plan pour continuer.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(
    BuildContext context,
    SubscriptionPlan plan,
    SubscriptionProvider prov,
    Subscription sub,
    bool isActive,
  ) {
    final isCurrentPlan = sub.planType == plan.type && isActive;
    final fee = _isAnnual ? plan.annualFee : plan.monthlyFee;
    final period = _isAnnual ? '/6 mois' : '/mois';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isCurrentPlan
            ? AppColors.primary.withValues(alpha: 0.05)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCurrentPlan
              ? AppColors.primary
              : Theme.of(context).dividerColor.withValues(alpha: 0.3),
          width: isCurrentPlan ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.name,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(plan.description,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0).format(fee),
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary)),
                    Text(period,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
            if (_isAnnual) ...[
              const SizedBox(height: 2),
              Text(plan.annualSavingsLabel,
                  style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF66BB6A),
                      fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            ...plan.features.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 16,
                          color: isCurrentPlan
                              ? AppColors.primary
                              : AppColors.success),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(f,
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                )),
            if (plan.extraSecretaryFee > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(Icons.person_add_rounded,
                        size: 16, color: AppColors.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('+ ${NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0).format(plan.extraSecretaryFee)}/paire secrétaire+surveillant',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => _showPaymentDialog(context, prov, plan),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isCurrentPlan
                      ? AppColors.success
                      : AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  isCurrentPlan
                      ? 'Renouveler'
                      : 'Choisir ${NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0).format(fee)} $period',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentPlanDetails(BuildContext context, Subscription sub) {
    final plan = SubscriptionPlan.fromType(sub.planType);

    final String typeLabel;
    if (sub.isTrial) {
      typeLabel = 'Essai gratuit';
    } else if (sub.lastPaymentDate == null) {
      typeLabel = 'Jamais payé';
    } else {
      typeLabel = sub.isAnnual ? 'Abonnement 6 mois' : 'Abonnement mensuel';
    }

    final String feeText;
    if (sub.isTrial) {
      feeText = 'Offert (1 mois)';
    } else {
      feeText = sub.formattedFee + sub.billingLabel;
    }

    final String statusText;
    if (sub.isExpired) {
      statusText = 'Expiré';
    } else if (sub.isTrial) {
      statusText = 'Essai — ${sub.daysRemaining} jours restants';
    } else {
      statusText = '${sub.daysRemaining} jours restants';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Détails de l\'abonnement',
                  style:
                      TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: sub.isActive && !sub.isExpired
                      ? AppColors.success.withValues(alpha: 0.15)
                      : AppColors.error.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  sub.isActive && !sub.isExpired ? 'Actif' : 'Inactif',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: sub.isActive && !sub.isExpired
                        ? AppColors.success
                        : AppColors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _detailRow('Plan', plan.name),
          _detailRow('Type', typeLabel),
          _detailRow('Statut', statusText),
          _detailRow('Début', sub.formattedStart),
          _detailRow('Expiration', sub.formattedExpiry),
          _detailRow('Frais', feeText),
          if (sub.planType.index >= PlanType.soloProDb.index)
            _detailRow('Secrétaires + Surveillants',
                sub.planType == PlanType.soloProDb
                    ? '1 secrétaire + 1 surveillant'
                    : '${subProv(context).maxSecretaries} secrétaires + ${subProv(context).maxSecretaries} surveillants'),
          if (sub.extraSecretariesCount > 0)
            _detailRow(
                'Paires sup.',
                '${sub.extraSecretariesCount} (+${(sub.extraSecretariesCount * plan.extraSecretaryFee).toStringAsFixed(0)} FCFA)'),
        ],
      ),
    );
  }

  SubscriptionProvider subProv(BuildContext context) =>
      context.read<SubscriptionProvider>();

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildContactInfo(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Icon(Icons.headset_mic, size: 28, color: AppColors.primary),
          const SizedBox(height: 8),
          const Text('Contact support',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('+229 01 61 14 07 59',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                  letterSpacing: 1)),
        ],
      ),
    );
  }

  Widget _buildActivationCodeButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ActivationCodeScreen(),
            ),
          );
        },
        icon: const Icon(Icons.vpn_key_rounded, size: 20),
        label: const Text('J\'ai un code d\'activation'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Future<void> _showPaymentDialog(
      BuildContext context, SubscriptionProvider prov, SubscriptionPlan plan) async {
    final baseFee = _isAnnual ? plan.annualFee : plan.monthlyFee;
    final period = _isAnnual ? '/6 mois' : '/mois';
    final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmer le paiement',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(plan.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text('${currencyFmt.format(baseFee)}$period',
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Vous allez être redirigé vers FedaPay pour finaliser le paiement.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Payer maintenant'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        final auth = context.read<AuthProvider>();
        final storeName = auth.config.storeName;
        final adminLogin = auth.config.adminLogin;
        final email = auth.config.email;

        await prov.payWithFedaPay(
          context: context,
          upgradeTo: plan.type,
          isAnnual: _isAnnual,
          customerName: storeName.isNotEmpty ? storeName : (adminLogin.isNotEmpty ? adminLogin : 'Client'),
          customerEmail: email.isNotEmpty ? email : null,
        );
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: ${e.toString()}'),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    }
  }
}
