import 'package:flutter/material.dart';
import 'legal_screen.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LegalScreen(
      title: 'POLITIQUE DE CONFIDENTIALITÉ',
      subtitle: 'Application Gest-Boutique',
      updatedOn: 'Dernière mise à jour : 2 novembre 2026',
      sections: const [
        LegalSection('1. PRÉSENTATION', [
          'Bienvenue sur Gest-Boutique, une application de gestion commerciale conçue pour simplifier et optimiser la gestion quotidienne des boutiques, magasins et entreprises.',
          'Gest-Boutique permet aux commerçants de gérer leurs ventes, leurs stocks, leurs clients, leurs fournisseurs, leurs dépenses, leurs bénéfices, leurs employés ainsi que leurs opérations financières.',
          'L\'application fonctionne en mode hybride, permettant aux utilisateurs de travailler avec ou sans connexion Internet, avec des fonctionnalités de sauvegarde cloud et de synchronisation entre plusieurs appareils.',
          'La présente politique explique comment les informations personnelles et commerciales des utilisateurs sont collectées, utilisées, stockées, protégées et éventuellement partagées.',
        ]),
        LegalSection('2. IDENTITÉ DU RESPONSABLE DE L\'APPLICATION', [
          'Le responsable de l\'application est :',
          '• Nom de l\'application : Gest-Boutique\n'
              '• Créateur et développeur : SOSSA M. Jonatan\n'
              '• Adresse e-mail : gestboutique01@gmail.com\n'
              '• Téléphone : +229 01 61 14 07 59\n'
              '• Pays : Bénin',
          'Pour toute question relative à la confidentialité et à la protection des données, les utilisateurs peuvent contacter directement le responsable à l\'adresse indiquée ci-dessus.',
        ]),
        LegalSection('3. INFORMATIONS COLLECTÉES', [
          'Dans le cadre de son fonctionnement, Gest-Boutique peut traiter plusieurs catégories de données.',
          '3.1. Informations des utilisateurs\n'
              '• Nom et prénom.\n'
              '• Adresse e-mail.\n'
              '• Numéro de téléphone.\n'
              '• Identifiants de connexion.\n'
              '• Informations relatives au compte et aux autorisations d\'accès.',
          '3.2. Informations commerciales\n'
              '• Nom de la boutique ou de l\'entreprise.\n'
              '• Informations sur les produits.\n'
              '• Prix d\'achat et prix de vente.\n'
              '• Quantités disponibles en stock.\n'
              '• Historique des ventes et des achats.\n'
              '• Recettes et dépenses.\n'
              '• Bénéfices et statistiques commerciales.',
          '3.3. Informations sur les clients\n'
              '• Noms et coordonnées des clients.\n'
              '• Numéros de téléphone, lorsqu\'ils sont renseignés.\n'
              '• Historique des achats.\n'
              '• Informations relatives aux dettes et crédits.\n'
              '• Historique des paiements.',
          '3.4. Informations sur les fournisseurs\n'
              '• Noms des fournisseurs.\n'
              '• Coordonnées et numéros de téléphone.\n'
              '• Historique des achats.\n'
              '• Informations relatives aux paiements et aux dettes fournisseurs.',
          '3.5. Informations sur les employés\n'
              '• Noms et prénoms.\n'
              '• Coordonnées, si renseignées.\n'
              '• Informations relatives aux comptes utilisateurs.\n'
              '• Rôles et autorisations d\'accès.\n'
              '• Informations nécessaires à la gestion du personnel.',
          '3.6. Informations techniques\n'
              'Selon les fonctionnalités utilisées, certaines informations techniques peuvent être traitées :\n'
              '• Type d\'appareil.\n'
              '• Version du système d\'exploitation.\n'
              '• Journaux d\'erreurs.\n'
              '• Informations relatives à la connexion.\n'
              '• Données nécessaires à la synchronisation et à la sauvegarde.',
        ]),
        LegalSection('4. UTILISATION DES INFORMATIONS', [
          'Les informations collectées sont utilisées uniquement dans le cadre des fonctionnalités et des services proposés par Gest-Boutique.',
          'Elles permettent notamment de :\n'
              '• Gérer les ventes et les opérations commerciales.\n'
              '• Suivre les entrées et sorties de stocks.\n'
              '• Enregistrer les achats et les approvisionnements.\n'
              '• Gérer les clients et les fournisseurs.\n'
              '• Suivre les dettes, les crédits et les remboursements.\n'
              '• Contrôler les dépenses, les recettes et les bénéfices.\n'
              '• Gérer les employés et leurs autorisations.\n'
              '• Générer des factures et des reçus.\n'
              '• Produire des rapports et statistiques.\n'
              '• Sauvegarder les données dans le cloud.\n'
              '• Synchroniser les informations entre plusieurs appareils.\n'
              '• Assurer le bon fonctionnement et la sécurité de l\'application.',
        ]),
        LegalSection('5. FONCTIONNEMENT HORS LIGNE ET EN LIGNE', [
          'Gest-Boutique fonctionne selon un système hybride.',
          '5.1. Mode hors ligne\n'
              'L\'utilisateur peut accéder aux fonctionnalités compatibles sans connexion Internet.\n'
              'Les données nécessaires sont enregistrées localement sur l\'appareil afin de permettre la continuité des activités commerciales.',
          '5.2. Mode en ligne\n'
              'Lorsque l\'appareil dispose d\'une connexion Internet, l\'application peut utiliser les services en ligne disponibles pour sauvegarder et synchroniser les informations.',
          '5.3. Synchronisation des données\n'
              'Les informations enregistrées hors ligne peuvent être synchronisées avec les services cloud lorsque la connexion Internet est rétablie, selon les paramètres et fonctionnalités de l\'application.\n'
              'L\'utilisateur doit veiller à conserver ses données et à effectuer régulièrement les sauvegardes nécessaires.',
        ]),
        LegalSection('6. SAUVEGARDE ET STOCKAGE DES DONNÉES', [
          'Gest-Boutique propose des fonctionnalités de sauvegarde cloud afin de faciliter la conservation des informations commerciales et leur récupération sur les appareils compatibles.',
          'Les données peuvent être stockées :\n'
              '• Sur l\'appareil de l\'utilisateur pour le fonctionnement hors ligne.\n'
              '• Sur des serveurs distants pour les fonctionnalités de sauvegarde cloud et de synchronisation.',
          'Les données transmises aux services cloud sont traitées dans le cadre de la fourniture des fonctionnalités correspondantes.',
          'La disponibilité des sauvegardes dépend notamment de la connexion Internet, du fonctionnement des services techniques et des conditions de stockage.',
        ]),
        LegalSection('7. PROTECTION ET SÉCURITÉ DES INFORMATIONS', [
          'La confidentialité et la sécurité des données constituent une priorité.',
          'Des mesures techniques et organisationnelles raisonnables sont mises en place afin de limiter les risques suivants :\n'
              '• Accès non autorisés.\n'
              '• Perte accidentelle des informations.\n'
              '• Modification frauduleuse des données.\n'
              '• Divulgation non autorisée.\n'
              '• Utilisation abusive des comptes.',
          'Les utilisateurs sont également responsables de la protection de leurs appareils, de leurs mots de passe et de leurs identifiants de connexion.',
          'Aucun système informatique ne pouvant garantir une sécurité absolue, une protection totale contre tous les risques ne peut être promise.',
        ]),
        LegalSection('8. PARTAGE DES DONNÉES AVEC DES TIERS', [
          'Gest-Boutique ne vend, ne loue et ne commercialise pas les données personnelles ou commerciales de ses utilisateurs.',
          'Certaines informations peuvent toutefois être traitées par des prestataires techniques lorsque cela est nécessaire au fonctionnement de l\'application, notamment pour :\n'
              '• L\'hébergement des données.\n'
              '• Le stockage cloud.\n'
              '• La sauvegarde des informations.\n'
              '• L\'authentification des utilisateurs.\n'
              '• La synchronisation entre appareils.\n'
              '• La maintenance et la sécurité technique.',
          'Les informations peuvent également être communiquées lorsque la loi ou une autorité légalement compétente l\'exige.',
        ]),
        LegalSection('9. CONFIDENTIALITÉ DES INFORMATIONS COMMERCIALES', [
          'Toutes les informations commerciales enregistrées dans Gest-Boutique sont considérées comme confidentielles.',
          'Cela concerne notamment :\n'
              '• Les chiffres d\'affaires.\n'
              '• Les bénéfices.\n'
              '• Les dépenses.\n'
              '• Les prix d\'achat et de vente.\n'
              '• Les stocks.\n'
              '• Les informations sur les clients.\n'
              '• Les informations sur les fournisseurs.\n'
              '• Les dettes et les crédits.\n'
              '• Les données relatives aux employés.',
          'Le responsable de Gest-Boutique ne doit pas exploiter ces informations à des fins commerciales indépendantes du service ni les divulguer sans autorisation, sauf obligation légale.',
        ]),
        LegalSection('10. CONSERVATION ET SUPPRESSION DES DONNÉES', [
          'Les informations sont conservées pendant la durée nécessaire à la fourniture des services de Gest-Boutique.',
          'L\'utilisateur peut demander la suppression de ses informations personnelles en contactant le responsable de l\'application.',
          'Les demandes de suppression sont examinées et traitées conformément aux obligations légales applicables.',
          'La suppression d\'un compte ne signifie pas nécessairement que toutes les copies présentes dans les sauvegardes techniques sont immédiatement effacées. Leur suppression intervient selon les délais et procédures applicables.',
        ]),
        LegalSection('11. DROITS DES UTILISATEURS', [
          'Conformément à la réglementation applicable en matière de protection des données personnelles, les utilisateurs peuvent notamment exercer les droits suivants :\n'
              '• Droit d\'accès à leurs informations personnelles.\n'
              '• Droit de rectification des données incorrectes.\n'
              '• Droit de demander la suppression de leurs données.\n'
              '• Droit de s\'opposer à certains traitements lorsque la réglementation le permet.\n'
              '• Droit de demander la limitation de certains traitements.\n'
              '• Droit de retirer leur consentement lorsque le traitement repose sur celui-ci.',
          'Pour exercer ces droits, l\'utilisateur peut envoyer une demande à : gestboutique01@gmail.com',
        ]),
        LegalSection('12. GESTION DES COMPTES ET DES AUTORISATIONS', [
          'Lorsque l\'application permet la gestion de plusieurs employés ou utilisateurs, les accès peuvent être définis en fonction des rôles et des autorisations attribués.',
          'Le propriétaire de la boutique ou l\'administrateur du compte est responsable de la gestion des accès accordés aux différents utilisateurs.',
          'Chaque utilisateur doit utiliser son compte de manière responsable et préserver la confidentialité de ses informations de connexion.',
        ]),
        LegalSection('13. FACTURES ET REÇUS', [
          'Gest-Boutique permet de générer des factures et des reçus contenant certaines informations relatives aux transactions commerciales.',
          'Ces documents peuvent comporter des informations sur les boutiques, les clients, les produits, les montants et les paiements.',
          'L\'utilisateur est responsable de l\'exactitude des informations saisies et de l\'utilisation des documents générés.',
        ]),
        LegalSection('14. PROTECTION DES MINEURS', [
          'Gest-Boutique est principalement destinée aux commerçants, entrepreneurs et professionnels.',
          'L\'application n\'est pas spécifiquement conçue pour les enfants et ne vise pas à collecter intentionnellement leurs informations personnelles.',
        ]),
        LegalSection('15. MODIFICATIONS DE LA POLITIQUE DE CONFIDENTIALITÉ', [
          'Cette politique peut être modifiée à tout moment afin de prendre en compte :\n'
              '• Les nouvelles fonctionnalités de l\'application.\n'
              '• Les évolutions techniques.\n'
              '• Les améliorations des dispositifs de sécurité.\n'
              '• Les modifications de la réglementation applicable.',
          'La version actualisée sera mise à disposition des utilisateurs par l\'intermédiaire de l\'application ou d\'un autre moyen de communication approprié.',
        ]),
        LegalSection('16. CONTACT ET ASSISTANCE', [
          'Pour toute question, demande d\'information, réclamation ou demande relative à la protection des données personnelles, veuillez contacter :',
          '• Responsable : SOSSA M. Jonatan\n'
              '• Application : Gest-Boutique\n'
              '• E-mail : gestboutique01@gmail.com\n'
              '• Téléphone : +229 01 61 14 07 59\n'
              '• Pays : Bénin',
          'Nous nous engageons à examiner les demandes relatives à la confidentialité et à apporter une réponse dans les délais prévus par la réglementation applicable.',
          'FIN DE LA POLITIQUE DE CONFIDENTIALITÉ\n'
              'En utilisant Gest-Boutique, vous reconnaissez avoir pris connaissance de la présente politique de confidentialité.',
        ]),
      ],
    );
  }
}
