import 'package:flutter/material.dart';
import 'legal_screen.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LegalScreen(
      title: 'Conditions générales d\'utilisation',
      subtitle:
          'Les présentes conditions encadrent l\'utilisation du service Gest-Boutique. En créant un compte, vous acceptez ces conditions.',
      updatedOn: 'Dernière mise à jour : 10 septembre 2026',
      sections: const [
        LegalSection('1. Objet', [
          'Gest-Boutique est un logiciel de gestion de boutique (ventes, stocks, clients, facturation, rapports) accessible en ligne et sur appareils mobiles.',
        ]),
        LegalSection('2. Création de compte', [
          'La création d\'un compte est gratuite et ouvre une période d\'essai de 30 jours. Vous êtes responsable de la confidentialité de vos identifiants de connexion. Toute activité effectuée depuis votre compte est de votre responsabilité.',
          'Vous vous engagez à fournir des informations exactes lors de la création de votre compte.',
        ]),
        LegalSection('3. Abonnements et paiement', [
          'Le service est proposé selon plusieurs formules payantes. Les tarifs mensuels et annuels sont affichés sur notre site. Le paiement est effectué en ligne via notre prestataire FedaPay.',
          'Sauf résiliation, l\'abonnement est reconduit automatiquement à son échéance. Vous pouvez résilier à tout moment depuis la rubrique Abonnement de l\'application.',
          'Les paiements effectués ne sont pas remboursables, sauf disposition légale contraire.',
        ]),
        LegalSection('4. Propriété des données', [
          'Les données que vous enregistrez dans l\'application (produits, clients, ventes) vous appartiennent. Nous ne les utilisons qu\'aux fins de fonctionnement du service et ne les transmettons jamais à des tiers à des fins commerciales.',
          'En cas de suppression de votre compte, vos données sont supprimées conformément à notre politique de confidentialité.',
        ]),
        LegalSection('5. Utilisation du service', [
          'Vous vous engagez à utiliser le service conformément à la loi et à ne pas tenter de compromettre sa sécurité.',
          'Le service est fourni « en l\'état ». Nous mettons en œuvre les moyens raisonnables pour garantir sa disponibilité, sans toutefois pouvoir garantir l\'absence totale d\'interruption.',
        ]),
        LegalSection('6. Disponibilité et maintenance', [
          'Des opérations de maintenance peuvent entraîner des interruptions temporaires. Nous nous efforçons de les programmer en dehors des heures de forte utilisation.',
          'Il vous appartient de conserver des sauvegardes préalables de vos données importantes et de vérifier régulièrement le bon fonctionnement des sauvegardes cloud.',
        ]),
        LegalSection('7. Limitation de responsabilité', [
          'Gest-Boutique ne saurait être tenu responsable des pertes indirectes (perte de chiffre d\'affaires, perte de données, interruption d\'activité) résultant de l\'utilisation ou de l\'impossibilité d\'utiliser le service.',
        ]),
        LegalSection('8. Résiliation et expiration', [
          'À l\'expiration de l\'essai ou de votre abonnement, certaines fonctionnalités peuvent devenir indisponibles jusqu\'au renouvellement. Vous pouvez réactiver votre abonnement à tout moment.',
          'En cas de non-respect des présentes conditions, nous nous réservons le droit de suspendre ou supprimer votre compte, après mise en demeure restée sans effet.',
        ]),
        LegalSection('9. Modification des conditions', [
          'Les présentes conditions peuvent être modifiées pour suivre l\'évolution du service ou les évolutions réglementaires. Les modifications vous seront notifiées dans l\'application et prendront effet dès leur publication.',
        ]),
        LegalSection('10. Droit applicable', [
          'Les présentes conditions sont soumises au droit en vigueur applicable au siège de l\'éditeur. En cas de litige, les tribunaux compétents seront saisis conformément à la loi.',
        ]),
      ],
    );
  }
}