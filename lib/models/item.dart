class Item {
  final int? id;
  final String srNo;
  final String englishDescription;
  final String model;
  final double price;
  final String scheme;
  final String category; // e.g., "Air Filter"
  final String type; // e.g., "CD70", "CG125"
  final String? notes;

  Item({
    this.id,
    required this.srNo,
    required this.englishDescription,
    required this.model,
    required this.price,
    required this.scheme,
    required this.category,
    required this.type,
    this.notes,
  });

  Item copyWith({
    int? id,
    String? srNo,
    String? englishDescription,
    String? model,
    double? price,
    String? scheme,
    String? category,
    String? type,
    String? notes,
  }) {
    return Item(
      id: id ?? this.id,
      srNo: srNo ?? this.srNo,
      englishDescription: englishDescription ?? this.englishDescription,
      model: model ?? this.model,
      price: price ?? this.price,
      scheme: scheme ?? this.scheme,
      category: category ?? this.category,
      type: type ?? this.type,
      notes: notes ?? this.notes,
    );
  }

  factory Item.fromMap(Map<String, Object?> map) {
    return Item(
      id: map['id'] as int?,
      srNo: (map['sr_no'] ?? '') as String,
      englishDescription: (map['english_description'] ?? '') as String,
      model: (map['model'] ?? '') as String,
      price: (map['price'] is int) ? (map['price'] as int).toDouble() : (map['price'] as num).toDouble(),
      scheme: (map['scheme'] ?? '') as String,
      category: (map['category'] ?? '') as String,
      type: (map['type'] ?? '') as String,
      notes: map['notes'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'sr_no': srNo,
      'english_description': englishDescription,
      'model': model,
      'price': price,
      'scheme': scheme,
      'category': category,
      'type': type,
      'notes': notes,
    };
  }
}
