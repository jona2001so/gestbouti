## Objective
- Gérer les dettes clients (paiement partiel, non-paiement, avance/dépôt) avec suivi de solde, et permettre l'annulation ou la modification des ventes existantes.

## Important Details
- 4 modes de paiement au checkout : payé intégralement, partiel, non payé (dette), avance/dépôt
- `Client.balance` : positif = dette, négatif = avance, mis à jour automatiquement à chaque vente
- La recherche du POS se réinitialise en quittant/réentrant la page (via `initState`)
- Chaque vente enregistre le `sellerName` (login du vendeur issu de `AuthProvider.currentLogin`)
- Affichage du vendeur sur les factures PDF et dans le détail facture
- Le système de réduction n'a pas encore été testé ni fusionné avec la gestion des dettes

## Work State
### Completed
- **Multilingue FR/EN** : `flutter_localizations` + `AppLocalizationsDelegate` + `LocaleProvider` + sélecteur dans Paramètres + toutes les chaînes visibles traduites (paramètres, abonnement, navigation, connexion)
- **Logo société** : import depuis la galerie → base64 → Sembast+Firestore ; affiché dans TopBar, Sidebar, DrawerMenu, et sur les PDF facture/bon de livraison
- **Réductions automatiques** : paliers par quantité configurés dans la fiche produit (`DiscountTier`), appliqués dans le POS avec prix barré + prix vert, total "Remise auto"
- **Réduction manuelle** : plafond max configurable par produit, champ "Remise:" dans le panier POS, total "Remise manuelle"
- **Recherche POS réinitialisée** : `PosScreen` converti en `StatefulWidget` avec `setSearchQuery('')` en `initState`
- **Vendeur sur les ventes** : `Order.sellerName` renseigné depuis `AuthProvider.currentLogin`, persisté, affiché dans le détail facture et les PDF
- **Dettes clients** : `PaymentStatus` enum (`paid`/`partial`/`unpaid`/`deposit`), `Order.amountPaid`, `Order.amountDue`, `Client.balance` mis à jour automatiquement au checkout
- **Checkout dialog** : 4 options de paiement avec radio boutons + champ montant pour partiel/dépôt
- **Affichage client** : solde (dette en rouge, avance en vert) sur la carte client + dans l'historique
- **Persistence** : tous les nouveaux champs (Order, Client) ajoutés à Sembast et Firestore
- **Annulation de vente** (`cancelOrder`) : restaure le stock via `StockProvider.addMovement` + ajuste `Client.balance` (annule la dette)
- **Modification de paiement** (`updatePayment`) : ajuste `amountPaid`, `paymentStatus` et `Client.balance`
- **UI détail facture** : boutons "Annuler la vente" (avec confirmation dialog) et "Ajuster paiement" (avec champ montant), masqués si déjà annulée ; affichage du statut de paiement (+ restant dû)

### Active
- (none)

### Blocked
- (none)

## Next Move
- Tester le système de réduction + s'assurer de la compatibilité avec la gestion des dettes

## Relevant Files
- `lib/models/order.dart` : `PaymentStatus`, `amountPaid`, `amountDue`, `sellerName`
- `lib/models/client.dart` : `balance`, `hasDebt`, `hasCredit`
- `lib/models/product.dart` : `DiscountTier`, `discountTiers`, `manualDiscountMax`
- `lib/providers/pos_provider.dart` : `checkout()` accepte `paymentStatus`/`amountPaid`/`clientProvider`/`customerId` ; `CartItem` avec auto discount + manual discount
- `lib/providers/order_provider.dart` : `addOrder()`, `updateOrderStatus()`, `cancelOrder()`, `updatePayment()`
- `lib/data/database_service.dart` : `updateOrderPayment()`
- `lib/data/sembast_database.dart` : implémentation `updateOrderPayment()`
- `lib/screens/pos/pos_screen.dart` : `StatefulWidget` avec reset recherche ; checkout dialog avec 4 options paiement ; panier avec infos réductions + remise manuelle
- `lib/screens/products/product_form_screen.dart` : section "Réductions automatiques" + "Réduction manuelle max"
- `lib/screens/clients/clients_screen.dart` : solde visible sur carte + historique avec statut paiement
- `lib/screens/invoices/invoices_screen.dart` : affichage vendeur + statut paiement + restant dû + boutons annulation/ajustement paiement
- `lib/utils/print_utils.dart` : logo société + vendeur sur les PDF facture/bon de livraison
- `lib/l10n/` : support multilingue FR/EN (`app_localizations.dart`, `locale_provider.dart`)
- `lib/providers/settings_provider.dart` : `logoBase64`, `pickLogo()`, `removeLogo()`
- `lib/widgets/top_bar.dart`, `sidebar.dart`, `drawer_menu.dart` : logo société affiché
- `pubspec.yaml` : `flutter_localizations`, `image_picker`
