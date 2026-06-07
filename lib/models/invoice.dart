class Invoice {
  final int? id;
  final String number;
  final String dateIso;
  final int? customerId;
  final double discountPercent; // invoice-level discount
  final double subTotal;
  final double total;

  Invoice({
    this.id,
    required this.number,
    required this.dateIso,
    this.customerId,
    required this.discountPercent,
    required this.subTotal,
    required this.total,
  });

  factory Invoice.fromMap(Map<String, Object?> map) {
    return Invoice(
      id: map['id'] as int?,
      number: (map['number'] ?? '') as String,
      dateIso: (map['date_iso'] ?? '') as String,
      customerId: map['customer_id'] as int?,
      discountPercent: (map['discount_percent'] is int)
          ? (map['discount_percent'] as int).toDouble()
          : (map['discount_percent'] as num).toDouble(),
      subTotal: (map['sub_total'] is int)
          ? (map['sub_total'] as int).toDouble()
          : (map['sub_total'] as num).toDouble(),
      total: (map['total'] is int)
          ? (map['total'] as int).toDouble()
          : (map['total'] as num).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'number': number,
      'date_iso': dateIso,
      'customer_id': customerId,
      'discount_percent': discountPercent,
      'sub_total': subTotal,
      'total': total,
    };
  }
}

class InvoiceItem {
  final int? id;
  final int invoiceId;
  final int? itemId;
  final String description;
  final double unitPrice;
  int quantity; // ✅ made non-final so it can be updated
  double lineTotal;

  InvoiceItem({
    this.id,
    required this.invoiceId,
    this.itemId,
    required this.description,
    required this.unitPrice,
    this.quantity = 1,
    double? lineTotal,
  }) : lineTotal = lineTotal ?? unitPrice * quantity;

  factory InvoiceItem.fromMap(Map<String, Object?> map) {
    final qty = (map['quantity'] as num).toInt();
    final price = (map['unit_price'] is int)
        ? (map['unit_price'] as int).toDouble()
        : (map['unit_price'] as num).toDouble();

    return InvoiceItem(
      id: map['id'] as int?,
      invoiceId: (map['invoice_id'] as num).toInt(),
      itemId: map['item_id'] as int?,
      description: (map['description'] ?? '') as String,
      unitPrice: price,
      quantity: qty,
      lineTotal: (map['line_total'] is int)
          ? (map['line_total'] as int).toDouble()
          : (map['line_total'] as num).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'invoice_id': invoiceId,
      'item_id': itemId,
      'description': description,
      'unit_price': unitPrice,
      'quantity': quantity,
      'line_total': lineTotal,
    };
  }

  /// ✅ Helper: increase/decrease quantity safely
  void increaseQuantity() {
    quantity++;
    lineTotal = unitPrice * quantity;
  }

  void decreaseQuantity() {
    if (quantity > 1) {
      quantity--;
      lineTotal = unitPrice * quantity;
    }
  }
}
