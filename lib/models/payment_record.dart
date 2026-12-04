class PaymentRecord {
  int id = 0;
  late int orderId;
  late double amount;
  String? type;
  DateTime? createdAt;

  PaymentRecord() {
    createdAt = DateTime.now();
    type = 'payment';
  }
}
