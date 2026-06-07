// lib/db/database.dart
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path_provider/path_provider.dart';

class AppDatabase {
  static Database? _db;

  /// Open / return the DB instance
  static Future<Database> instance() async {
    if (_db != null) return _db!;

    if (Platform.isWindows) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final Directory dir = await getApplicationDocumentsDirectory();
    final String dbPath = p.join(dir.path, 'al_haseeb_invoice.sqlite');

    _db = await openDatabase(
      dbPath,
      version: 9, // 🔼 bumped version
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 4) {
          await _safeExecute(db, "ALTER TABLE invoices ADD COLUMN status TEXT DEFAULT 'final';");
          await _safeExecute(db, "ALTER TABLE invoices ADD COLUMN customer_name TEXT;");
          await _safeExecute(db, "ALTER TABLE invoices ADD COLUMN customer_phone TEXT;");
        }
        if (oldVersion < 5) {
          await _safeExecute(db, "ALTER TABLE invoices ADD COLUMN number TEXT;");
        }
        if (oldVersion < 6) {
          await _safeExecute(db, '''
            CREATE TABLE IF NOT EXISTS invoice_items(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              invoice_id INTEGER,
              item_id INTEGER,
              description TEXT,
              unit_price REAL,
              quantity INTEGER,
              line_total REAL
            );
          ''');
        }
        if (oldVersion < 7) {
          await _safeExecute(db, "ALTER TABLE items ADD COLUMN company TEXT;");
        }
        if (oldVersion < 9) {
          // ensure column exists even if table was created without it
          await _safeExecute(db, "ALTER TABLE items ADD COLUMN company TEXT;");
        }
      },
    );

    return _db!;
  }

  /// Run SQL but ignore "duplicate column" or similar errors
  static Future<void> _safeExecute(Database db, String sql) async {
    try {
      await db.execute(sql);
    } catch (e) {
      // ignore if already applied
    }
  }

  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sr_no TEXT,
        company TEXT,
        english_description TEXT,
        model TEXT,
        price REAL,
        scheme TEXT,
        category TEXT,
        type TEXT,
        notes TEXT,
        UNIQUE(company, english_description, model)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS customers(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        phone TEXT,
        address TEXT,
        discount_percent REAL DEFAULT 0
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoices(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        number TEXT,
        date_iso TEXT,
        customer_id INTEGER,
        customer_name TEXT,
        customer_phone TEXT,
        discount_percent REAL,
        sub_total REAL,
        total REAL,
        status TEXT DEFAULT 'final',
        FOREIGN KEY(customer_id) REFERENCES customers(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoice_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER,
        item_id INTEGER,
        description TEXT,
        unit_price REAL,
        quantity INTEGER,
        line_total REAL,
        FOREIGN KEY(invoice_id) REFERENCES invoices(id),
        FOREIGN KEY(item_id) REFERENCES items(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS settings(
        id INTEGER PRIMARY KEY CHECK (id = 1),
        business_name TEXT,
        phone TEXT,
        address TEXT,
        invoice_prefix TEXT,
        next_seq INTEGER,
        logo_path TEXT
      );
    ''');

    final existing = await db.query('settings', where: 'id = ?', whereArgs: [1]);
    if (existing.isEmpty) {
      await db.insert('settings', {
        'id': 1,
        'business_name': 'Al Haseeb Traders',
        'phone': '03077220217',
        'address': '58 McLeod Road, Lahore',
        'invoice_prefix': '2025-09-INV-',
        'next_seq': 1,
        'logo_path': null,
      });
    }
  }

  // --------------------------
  // Invoice number helpers
  // --------------------------
  static Future<String> getNextInvoiceNumber() async {
    final db = await instance();
    final s = (await db.query('settings', where: 'id = ?', whereArgs: [1])).first;
    final prefix = (s['invoice_prefix'] ?? '2025-09-INV-') as String;
    final nextSeq = (s['next_seq'] ?? 1) as int;
    return prefix + nextSeq.toString().padLeft(4, '0');
  }

  static Future<int> bumpNextSeq() async {
    final db = await instance();
    final s = (await db.query('settings', where: 'id=1')).first;
    final cur = (s['next_seq'] ?? 1) as int;
    final next = cur + 1;
    await db.update('settings', {'next_seq': next}, where: 'id=1');
    return next;
  }

  // --------------------------
  // 🚀 Invoice Helpers
  // --------------------------
  static Future<int> createInvoice({
    required String invoiceNumber,
    required String dateIso,
    int? customerId,
    String? customerName,
    String? customerPhone,
    required double discountPercent,
    required double subTotal,
    required double total,
    required String status,
  }) async {
    final db = await instance();
    return await db.insert('invoices', {
      'number': invoiceNumber,
      'date_iso': dateIso,
      'customer_id': customerId,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'discount_percent': discountPercent,
      'sub_total': subTotal,
      'total': total,
      'status': status,
    });
  }

  static Future<int> saveInvoice({
    required int id,
    required String invoiceNumber,
    required String dateIso,
    int? customerId,
    String? customerName,
    String? customerPhone,
    required String status,
    required double subTotal,
    required double discountPercent,
    required double total,
  }) async {
    final db = await instance();
    return await db.update(
      'invoices',
      {
        'number': invoiceNumber,
        'date_iso': dateIso,
        'customer_id': customerId,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'discount_percent': discountPercent,
        'sub_total': subTotal,
        'total': total,
        'status': status,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<int> updateInvoice({
    required int id,
    required Map<String, dynamic> fields,
  }) async {
    final db = await instance();
    return await db.update('invoices', fields, where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, dynamic>>> getInvoices({
    String? status,
    String? dateIso,
  }) async {
    final db = await instance();
    String where = '';
    List<dynamic> whereArgs = [];

    if (status != null) {
      where += (where.isEmpty ? '' : ' AND ') + 'status = ?';
      whereArgs.add(status);
    }
    if (dateIso != null) {
      where += (where.isEmpty ? '' : ' AND ') + 'date_iso LIKE ?';
      whereArgs.add('$dateIso%');
    }

    return await db.query(
      'invoices',
      where: where.isEmpty ? null : where,
      whereArgs: whereArgs,
      orderBy: 'date_iso DESC, id DESC',
    );
  }

  static Future<Map<String, dynamic>?> getInvoiceById(int id) async {
    final db = await instance();
    final result = await db.query('invoices', where: 'id = ?', whereArgs: [id]);
    return result.isNotEmpty ? result.first : null;
  }

  static Future<int> addInvoiceItem({
    required int invoiceId,
    int? itemId,
    required String description,
    required double unitPrice,
    required int quantity,
    required double lineTotal,
  }) async {
    final db = await instance();
    return await db.insert('invoice_items', {
      'invoice_id': invoiceId,
      'item_id': itemId,
      'description': description,
      'unit_price': unitPrice,
      'quantity': quantity,
      'line_total': lineTotal,
    });
  }

  static Future<List<Map<String, dynamic>>> getInvoiceItems(int invoiceId) async {
    final db = await instance();
    return await db.query('invoice_items', where: 'invoice_id = ?', whereArgs: [invoiceId]);
  }

  static Future<void> deleteInvoice(int id) async {
    final db = await instance();
    await db.delete('invoice_items', where: 'invoice_id = ?', whereArgs: [id]);
    await db.delete('invoices', where: 'id = ?', whereArgs: [id]);
  }

  // --------------------------
  // 🚀 Item Helpers
  // --------------------------
  static Future<void> insertOrUpdateItem(Map<String, dynamic> item) async {
    final db = await instance();

    if (!item.containsKey('company') || item['company'] == null || (item['company'] as String).trim().isEmpty) {
      throw Exception("company must be provided for each item");
    }

    final String company = item['company'] as String;
    final String desc = item['english_description'] as String? ?? '';
    final String model = item['model'] as String? ?? '';

    final existing = await db.query(
      'items',
      where: 'company = ? AND english_description = ? AND model = ?',
      whereArgs: [company, desc, model],
    );

    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update('items', item, where: 'id = ?', whereArgs: [id]);
    } else {
      await db.insert('items', item);
    }
  }

  // --------------------------
  // 🚀 Customer Helpers
  // --------------------------
  static Future<List<Map<String, dynamic>>> getCustomers() async {
    final db = await instance();
    return await db.query('customers', orderBy: 'name ASC');
  }

  static Future<Map<String, dynamic>?> getCustomerById(int id) async {
    final db = await instance();
    final result = await db.query('customers', where: 'id = ?', whereArgs: [id]);
    return result.isNotEmpty ? result.first : null;
  }

  static Future<int> insertCustomer(Map<String, dynamic> customer) async {
    final db = await instance();
    return await db.insert('customers', customer);
  }

  static Future<int> updateCustomer(int id, Map<String, dynamic> customer) async {
    final db = await instance();
    return await db.update('customers', customer, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteCustomer(int id) async {
    final db = await instance();
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }
}
