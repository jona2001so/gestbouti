/// Indicatifs téléphoniques pays (drapeau + code) pour le champ téléphone
/// lors de la création de compte, façon « grandes plateformes ».
class CountryCode {
  final String name;
  final String flag;
  final String dialCode;

  const CountryCode(this.name, this.flag, this.dialCode);
}

const List<CountryCode> countryCodes = [
  CountryCode('Côte d\'Ivoire', '🇨🇮', '+225'),
  CountryCode('Bénin', '🇧🇯', '+229'),
  CountryCode('Cameroun', '🇨🇲', '+237'),
  CountryCode('Sénégal', '🇸🇳', '+221'),
  CountryCode('Togo', '🇹🇬', '+228'),
  CountryCode('Guinée', '🇬🇳', '+224'),
  CountryCode('Mali', '🇲🇱', '+223'),
  CountryCode('Burkina Faso', '🇧🇫', '+226'),
  CountryCode('Niger', '🇳🇪', '+227'),
  CountryCode('Rép. Dém. Congo', '🇨🇩', '+243'),
  CountryCode('Congo', '🇨🇬', '+242'),
  CountryCode('Gabon', '🇬🇦', '+241'),
  CountryCode('Ghana', '🇬🇭', '+233'),
  CountryCode('Nigeria', '🇳🇬', '+234'),
  CountryCode('France', '🇫🇷', '+33'),
  CountryCode('Belgique', '🇧🇪', '+32'),
  CountryCode('Suisse', '🇨🇭', '+41'),
  CountryCode('Maroc', '🇲🇦', '+212'),
  CountryCode('Algérie', '🇩🇿', '+213'),
  CountryCode('Tunisie', '🇹🇳', '+216'),
  CountryCode('Mauritanie', '🇲🇷', '+222'),
  CountryCode('Guinée-Bissau', '🇬🇼', '+245'),
  CountryCode('États-Unis', '🇺🇸', '+1'),
  CountryCode('Canada', '🇨🇦', '+1'),
  CountryCode('Royaume-Uni', '🇬🇧', '+44'),
];