class Customer {
  final int? id;
  final String name;
  final String phone;
  final String? address;
  final double discountPercent; // e.g., 8.0

  Customer({
    this.id,
    required this.name,
    required this.phone,
    this.address,
    this.discountPercent = 0.0,
  });

  factory Customer.fromMap(Map<String, Object?> map) {
    return Customer(
      id: map['id'] as int?,
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      address: map['address'] as String?,
      discountPercent: (map['discount_percent'] is int)
          ? (map['discount_percent'] as int).toDouble()
          : (map['discount_percent'] as num).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'discount_percent': discountPercent,
    };
  }
}
