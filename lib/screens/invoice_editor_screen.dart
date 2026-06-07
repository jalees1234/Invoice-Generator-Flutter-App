import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database.dart';
import '../utils/pdf_service.dart';
import '../utils/whatsapp.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'dart:io';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:async';

class InvoiceEditorScreen extends StatefulWidget {
  final int? invoiceId;   // if provided, load existing draft

  const InvoiceEditorScreen({super.key, this.invoiceId});
  @override
  State<InvoiceEditorScreen> createState() => _InvoiceEditorScreenState();
}

class _InvoiceEditorScreenState extends State<InvoiceEditorScreen> {
  final _customerName = TextEditingController();
  final _customerPhone = TextEditingController();
  final _discountPercent = TextEditingController(text: '0');
  int? _customerId;
  List<_Line> _lines = [];
  String? _invoiceNumber;
  int? _invoiceId;       // store current invoice ID if draft exists
  bool _isDraft = true;  // default: working on a draft

  @override
  void initState() {
    super.initState();
    if (widget.invoiceId != null) {
      _loadInvoice(widget.invoiceId!);
    } else {
      _prepareInvoiceNumber();
    }
  }

  Future<void> _loadInvoice(int id) async {
    final invoice = await AppDatabase.getInvoiceById(id);
    if (invoice == null) return;
    final items = await AppDatabase.getInvoiceItems(id);

    setState(() {
      _invoiceId = id;
      _invoiceNumber = invoice['number'] as String;
      _customerId = invoice['customer_id'] as int?;
      _customerName.text = (invoice['customer_name'] ?? '') as String;   // ✅ load name
      _customerPhone.text = (invoice['customer_phone'] ?? '') as String; // ✅ load phone
      _discountPercent.text = (invoice['discount_percent'] ?? 0).toString();
      _isDraft = (invoice['status'] == 'draft');
      _lines = items.map((it) => _Line(
        description: (it['description'] ?? '') as String,
        unitPrice: (it['unit_price'] as num).toDouble(),
        quantity: it['quantity'] as int,
      )).toList();
    });
  }

  Future<void> _prepareInvoiceNumber() async {
    final db = await AppDatabase.instance();
    final s = (await db.query('settings', where: 'id=1')).first;
    final prefix = (s['invoice_prefix'] ?? '2025-09-INV-') as String;
    final nextSeq = (s['next_seq'] ?? 1) as int;
    setState(() {
      _invoiceNumber = prefix + nextSeq.toString().padLeft(4, '0');
    });
  }

  Future<List<Map<String, Object?>>> _searchItems(String q) async {
    final db = await AppDatabase.instance();
    final like = '%$q%';
    return db.query(
      'items',
      where:
      'english_description LIKE ? OR model LIKE ? OR category LIKE ? OR type LIKE ?',
      whereArgs: [like, like, like, like],
      limit: 50,
    );
  }

  // ---------- REPLACE your existing _addLineFromItem(...) with this ----------
  Future<void> _addLineFromItem(Map<String, Object?> item, {int qty = 1}) async {
    final englishDesc = (item['english_description'] ?? '') as String;
    final model = (item['model'] ?? '') as String;
    final company = (item['company_name'] ?? '') as String;

    final desc = "$englishDesc $model • $company".trim();

    final dynamic rawPrice = item['price'];
    double price = 0.0;
    if (rawPrice is num) {
      price = rawPrice.toDouble();
    } else {
      price = double.tryParse(rawPrice?.toString() ?? '0') ?? 0.0;
    }

    setState(() {
      _lines.add(
        _Line(
          description: desc,
          unitPrice: price,
          quantity: qty,
        ),
      );
    });
  }

  double get subTotal => _lines.fold(0.0, (p, e) => p + e.lineTotal);
  double get discountPercent => double.tryParse(_discountPercent.text) ?? 0.0;
  double get total => subTotal - (subTotal * discountPercent / 100);

  // ✅ Add this helper function inside _InvoicesHistoryScreenState
  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      var status = await Permission.manageExternalStorage.status;
      if (!status.isGranted) {
        status = await Permission.manageExternalStorage.request();
      }

      // For Android < 11 fallback
      if (!status.isGranted) {
        status = await Permission.storage.request();
      }

      return status.isGranted;
    }
    return true; // iOS usually doesn’t need explicit storage permission
  }

  Future<void> _saveAndPdfAndShare() async {
    try {
      if (_lines.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No items to save.')),
          );
        }
        return;
      }

      // ✅ Ask for storage permission
      if (!await _requestStoragePermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Storage permission denied.")),
          );
        }
        return;
      }

      final db = await AppDatabase.instance();
      final s = (await db.query('settings', where: 'id=1')).first;

      final now = DateTime.now();
      final id = await _finalizeInvoice();
      final number = _invoiceNumber ?? 'INV-$id';

      // Build lines
      final mappedLines = _lines
          .map((e) => {
        'description': e.description,
        'qty': e.quantity,
        'unitPrice': e.unitPrice,
        'lineTotal': e.lineTotal,
      })
          .toList();

      // Generate PDF
      final pdfPath = await PdfService.createInvoicePdf(
        businessName: (s['business_name'] ?? '') as String,
        phone: (s['phone'] ?? '') as String,
        address: (s['address'] ?? '') as String,
        logoPath: s['logo_path'] as String?,
        invoiceNumber: number,
        date: now,
        customerName: _customerName.text.isEmpty ? null : _customerName.text,
        customerPhone: _customerPhone.text,
        lines: mappedLines,
        subTotal: subTotal,
        discountPercent: discountPercent,
        total: total,
        format: "A4",
      );

      // ✅ Save to Downloads
      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!downloadsDir.existsSync()) {
        downloadsDir.createSync(recursive: true);
      }
      final outFile = File('${downloadsDir.path}/$number.pdf');
      await File(pdfPath).copy(outFile.path);

      if (!mounted) return;

      // Share
      await Share.shareXFiles(
        [XFile(outFile.path)],
        text: 'Invoice $number',
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF saved to Downloads: ${outFile.path}')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
      }
    }
  }

  Future<void> _saveDraft() async {
    final db = await AppDatabase.instance();
    final now = DateTime.now();

    // ✅ For drafts, generate a unique identifier
    final invoiceNumber = _invoiceNumber ??
        'DRAFT-${DateFormat('yyyyMMdd-HHmmss').format(now)}';

    if (_invoiceId == null) {
      // Create new draft invoice
      _invoiceId = await AppDatabase.createInvoice(
        invoiceNumber: invoiceNumber, // 🔥 FIXED
        dateIso: DateFormat('yyyy-MM-dd').format(now),
        customerId: _customerId,
        customerName: _customerName.text.isEmpty ? null : _customerName.text,
        customerPhone: _customerPhone.text.isEmpty ? null : _customerPhone.text,
        discountPercent: discountPercent,
        subTotal: subTotal,
        total: total,
        status: 'draft',
      );
    } else {
      // Update existing draft
      await AppDatabase.updateInvoice(
        id: _invoiceId!,
        fields: {
          'customer_id': _customerId,
          'customer_name':
          _customerName.text.isEmpty ? null : _customerName.text,
          'customer_phone':
          _customerPhone.text.isEmpty ? null : _customerPhone.text,
          'discount_percent': discountPercent,
          'sub_total': subTotal,
          'total': total,
          'status': 'draft',
        },
      );

      await db.delete('invoice_items',
          where: 'invoice_id = ?', whereArgs: [_invoiceId]);
    }

    // Save items
    for (final l in _lines) {
      await AppDatabase.addInvoiceItem(
        invoiceId: _invoiceId!,
        description: l.description,
        unitPrice: l.unitPrice,
        quantity: l.quantity,
        lineTotal: l.lineTotal,
      );
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Draft saved successfully')),
      );
    }
  }
  Future<void> _pickCustomerFromHistory() async {
    final db = await AppDatabase.instance();
    final customers =
    await db.query('customers', orderBy: 'name ASC', limit: 500);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Select Customer'),
          content: SizedBox(
            width: 400,
            height: 400,
            child: ListView.builder(
              itemCount: customers.length,
              itemBuilder: (c, i) {
                final cu = customers[i];
                return ListTile(
                  title: Text((cu['name'] ?? '') as String),
                  subtitle: Text((cu['phone'] ?? '') as String),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      _customerId = cu['id'] as int?;
                      _customerName.text = (cu['name'] ?? '') as String;
                      _customerPhone.text = (cu['phone'] ?? '') as String;
                      final dp = (cu['discount_percent'] ?? 0) as num;
                      _discountPercent.text = dp.toString();
                    });
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveCustomerToMaster() async {
    final name = _customerName.text.trim();
    if (name.isEmpty) return;
    final db = await AppDatabase.instance();
    int? existingId;
    final existing = await db.query(
      'customers',
      where: 'name=? AND phone=?',
      whereArgs: [name, _customerPhone.text],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      existingId = existing.first['id'] as int;
      await db.update(
        'customers',
        {
          'address': null,
          'discount_percent': double.tryParse(_discountPercent.text) ?? 0.0,
        },
        where: 'id=?',
        whereArgs: [existingId],
      );
    } else {
      existingId = await db.insert('customers', {
        'name': name,
        'phone': _customerPhone.text,
        'address': null,
        'discount_percent': double.tryParse(_discountPercent.text) ?? 0.0,
      });
    }
    setState(() {
      _customerId = existingId;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Customer saved to master')));
    }
  }

  void _addItem() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final ctrl = TextEditingController();
        List<Map<String, Object?>> results = [];
        Map<String, Object?>? selectedItem;
        int footerQty = 1;
        Timer? _debounce;

        return StatefulBuilder(
          builder: (ctx, setM) {
            Future<void> doSearch(String q) async {
              // debounce
              if (_debounce?.isActive ?? false) _debounce!.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () async {
                List<Map<String, Object?>> newResults = [];

                if (q.trim().isNotEmpty) {
                  final db = await AppDatabase.instance();

                  final prefixLike = '$q%';
                  final prefixMatches = await db.query(
                    'items',
                    where: '''
                    english_description LIKE ? 
                    OR model LIKE ? 
                    OR category LIKE ? 
                    OR type LIKE ? 
                    OR sr_no LIKE ? 
                    OR notes LIKE ?
                  ''',
                    whereArgs: [
                      prefixLike,
                      prefixLike,
                      prefixLike,
                      prefixLike,
                      prefixLike,
                      prefixLike
                    ],
                    limit: 50,
                  );

                  final containsLike = '%$q%';
                  final containsMatches = await db.query(
                    'items',
                    where: '''
                    english_description LIKE ? 
                    OR model LIKE ? 
                    OR category LIKE ? 
                    OR type LIKE ? 
                    OR sr_no LIKE ? 
                    OR notes LIKE ?
                  ''',
                    whereArgs: [
                      containsLike,
                      containsLike,
                      containsLike,
                      containsLike,
                      containsLike,
                      containsLike
                    ],
                    limit: 50,
                  );

                  final seen = <String>{};
                  newResults = [
                    ...prefixMatches.where((e) =>
                        seen.add((e['id'] ?? e.toString()).toString())),
                    ...containsMatches.where((e) =>
                        seen.add((e['id'] ?? e.toString()).toString())),
                  ];
                }

                setM(() {
                  results = newResults;
                });
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(12),
                height: MediaQuery.of(sheetContext).size.height * 0.80,
                child: Column(
                  children: [
                    // Search bar
                    TextField(
                      controller: ctrl,
                      decoration: const InputDecoration(
                        hintText: 'Search by name, model, category...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => doSearch(v),
                      onSubmitted: (_) => FocusScope.of(ctx).unfocus(),
                    ),
                    const SizedBox(height: 8),

                    // Results
                    if (results.isNotEmpty)
                      Expanded(
                        child: ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, i) {
                            final it = results[i];
                            int itemQty = 1;

                            final desc =
                            (it['english_description'] ?? '').toString();
                            final model = (it['model'] ?? '').toString();
                            final company =
                            (it['company'] ?? '').toString(); // ✅ FIXED

                            final dynamic rawPrice = it['price'];
                            double price = 0.0;
                            if (rawPrice is num) {
                              price = rawPrice.toDouble();
                            } else {
                              price =
                                  double.tryParse(rawPrice?.toString() ?? '0') ??
                                      0.0;
                            }

                            return StatefulBuilder(
                              builder: (context, setQ) {
                                return ListTile(
                                  title: Text("$desc $model • $company"),
                                  subtitle: Text(
                                    "Rs. ${price.toStringAsFixed(2)} • ${(it['category'] ?? '')}",
                                  ),
                                  onTap: () {
                                    setM(() {
                                      selectedItem = it;
                                      footerQty = 1;
                                    });
                                  },
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.remove_circle,
                                            size: 20),
                                        onPressed: () {
                                          if (itemQty > 1) setQ(() => itemQty--);
                                        },
                                      ),
                                      Text(itemQty.toString()),
                                      IconButton(
                                        icon: const Icon(Icons.add_circle,
                                            size: 20),
                                        onPressed: () => setQ(() => itemQty++),
                                      ),
                                      const SizedBox(width: 6),
                                      ElevatedButton(
                                        onPressed: () {
                                          _addLineFromItem(it, qty: itemQty);
                                          Navigator.of(sheetContext).pop();
                                        },
                                        child: const Text('Add'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      )
                    else
                      Expanded(
                        child: Center(
                          child: Text(
                            ctrl.text.trim().isEmpty
                                ? 'Type to search items...'
                                : 'No items found',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ),
                      ),

                    // Sticky footer
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              selectedItem == null
                                  ? 'No item selected'
                                  : '${(selectedItem!['english_description'] ?? '')} ${(selectedItem!['model'] ?? '')} • ${(selectedItem!['company'] ?? '')}', // ✅ FIXED
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle),
                            onPressed: () {
                              if (footerQty > 1) setM(() => footerQty--);
                            },
                          ),
                          Text(
                            footerQty.toString(),
                            style: const TextStyle(fontSize: 16),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle),
                            onPressed: () => setM(() => footerQty++),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.add_shopping_cart),
                            label: const Text('Add Selected'),
                            onPressed: selectedItem == null
                                ? null
                                : () {
                              _addLineFromItem(selectedItem!,
                                  qty: footerQty);
                              Navigator.of(sheetContext).pop();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _printInvoice() async {
    if (_lines.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No items to print.')));
      }
      return;
    }

    // ✅ Ask for storage permission
    if (!await _requestStoragePermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Storage permission denied.")),
        );
      }
      return;
    }

    Future<void> _generateForFormat(String formatLabel) async {
      final db = await AppDatabase.instance();
      final s = (await db.query('settings', where: 'id=1')).first;

      final now = DateTime.now();
      final id = await _finalizeInvoice();
      final number = _invoiceNumber ?? 'INV-$id';

      final mappedLines = _lines
          .map((e) => {
        'description': e.description,
        'qty': e.quantity,
        'unitPrice': e.unitPrice,
        'lineTotal': e.lineTotal,
      })
          .toList();

      final pdfPath = await PdfService.createInvoicePdf(
        businessName: (s['business_name'] ?? '') as String,
        phone: (s['phone'] ?? '') as String,
        address: (s['address'] ?? '') as String,
        logoPath: s['logo_path'] as String?,
        invoiceNumber: number,
        date: now,
        customerName: _customerName.text.isEmpty ? null : _customerName.text,
        customerPhone: _customerPhone.text,
        lines: mappedLines,
        subTotal: subTotal,
        discountPercent: discountPercent,
        total: total,
        format: formatLabel,
      );

      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!downloadsDir.existsSync()) {
        downloadsDir.createSync(recursive: true);
      }
      final outFile = File('${downloadsDir.path}/$number-$formatLabel.pdf');
      await File(pdfPath).copy(outFile.path);

      if (!mounted) return;

      await Share.shareXFiles(
        [XFile(outFile.path)],
        text: 'Invoice $number ($formatLabel)',
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF saved to Downloads: ${outFile.path}')),
      );
    }

    // Pick format
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('A4 (Default)'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _generateForFormat('A4');
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('Letter (8.5 × 11")'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _generateForFormat('Letter');
                },
              ),
              ListTile(
                leading: const Icon(Icons.receipt_long),
                title: const Text('Thermal (80mm)'),
                subtitle: const Text('Compact width for receipt printers'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _generateForFormat('Thermal');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<int> _finalizeInvoice() async {
    final now = DateTime.now();
    final db = await AppDatabase.instance();

    // Always assign a NEW invoice number for final
    final nextNumber = await AppDatabase.getNextInvoiceNumber();

    int id;

    if (_invoiceId != null && _isDraft) {
      // Update existing draft to FINAL
      await db.update(
        'invoices',
        {
          'number': nextNumber,
          'date_iso': DateFormat('yyyy-MM-dd').format(now),
          'customer_id': _customerId,
          'customer_name': _customerName.text.isEmpty ? null : _customerName.text,
          'customer_phone': _customerPhone.text.isEmpty ? null : _customerPhone.text,
          'discount_percent': discountPercent,
          'sub_total': subTotal,
          'total': total,
          'status': 'final',
        },
        where: 'id = ?',
        whereArgs: [_invoiceId],
      );

      id = _invoiceId!;
    } else {
      // Create new final invoice
      id = await AppDatabase.createInvoice(
        invoiceNumber: nextNumber,
        dateIso: DateFormat('yyyy-MM-dd').format(now),
        customerId: _customerId,
        customerName: _customerName.text.isEmpty ? null : _customerName.text,
        customerPhone: _customerPhone.text.isEmpty ? null : _customerPhone.text,
        discountPercent: discountPercent,
        subTotal: subTotal,
        total: total,
        status: 'final',
      );
    }

    // Delete old items and save new ones
    await db.delete('invoice_items', where: 'invoice_id = ?', whereArgs: [id]);
    for (final l in _lines) {
      await AppDatabase.addInvoiceItem(
        invoiceId: id,
        description: l.description,
        unitPrice: l.unitPrice,
        quantity: l.quantity,
        lineTotal: l.lineTotal,
      );
    }

    // ✅ Bump the counter so the next invoice number increments
    await AppDatabase.bumpNextSeq();

    // Update local state
    setState(() {
      _invoiceId = id;
      _invoiceNumber = nextNumber;
      _isDraft = false;
    });

    return id;
  }

  void _startNewInvoice() {
    setState(() {
      _invoiceId = null;
      _customerId = null;
      _customerName.clear();
      _customerPhone.clear();
      _discountPercent.clear();
      _lines.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Started a new invoice')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice Editor'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New Invoice',
            onPressed: _startNewInvoice,
          ),
        ],
      ),
      body: SafeArea(

        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 200,
                    child: TextField(
                      controller: _customerName,
                      decoration:
                      const InputDecoration(labelText: 'Customer Name'),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: TextField(
                      controller: _customerPhone,
                      decoration:
                      const InputDecoration(labelText: 'Customer Phone'),
                    ),
                  ),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _discountPercent,
                      keyboardType: TextInputType.number,
                      decoration:
                      const InputDecoration(labelText: 'Discount %'),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _pickCustomerFromHistory,
                    icon: const Icon(Icons.history),
                    label: const Text('Pick from History'),
                  ),
                  ElevatedButton.icon(
                    onPressed: _saveCustomerToMaster,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Save Customer'),
                  ),
                ],
              ),

              const SizedBox(height: 12),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Item'),
                  ),
                  const SizedBox(width: 8),
                  if (_invoiceNumber != null)
                    Expanded(
                      child: AutoSizeText(
                        'Invoice #: $_invoiceNumber',
                        maxLines: 1,         // keep it on one line
                        minFontSize: 10,     // shrink down but stay readable
                        style: const TextStyle(fontSize: 16), // default size
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              /// Items list
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _lines.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (c, i) {
                  final l = _lines[i];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.description,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle),
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              setState(() {
                                if (l.quantity > 1) l.quantity -= 1;
                              });
                            },
                          ),
                          SizedBox(
                            width: 36,
                            child: TextField(
                              controller: TextEditingController(
                                  text: l.quantity.toString()),
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.all(4),
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                setState(() {
                                  final parsed =
                                      int.tryParse(v) ?? l.quantity;
                                  l.quantity = (parsed < 1) ? 1 : parsed;
                                });
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle),
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              setState(() {
                                l.quantity += 1;
                              });
                            },
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 70,
                            child: TextField(
                              controller: TextEditingController(
                                  text: l.unitPrice.toStringAsFixed(1)),
                              keyboardType: TextInputType.number,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                labelText: 'Price',
                                isDense: true,
                              ),
                              onChanged: (v) {
                                setState(() {
                                  l.unitPrice =
                                      double.tryParse(v) ?? l.unitPrice;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l.lineTotal.toStringAsFixed(1),
                            style: const TextStyle(fontSize: 12),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() => _lines.removeAt(i));
                            },
                            icon: const Icon(Icons.delete, color: Colors.red),
                            iconSize: 20,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Subtotal: ${subTotal.toStringAsFixed(2)}'),
                    Text(
                        'Discount: ${(subTotal * discountPercent / 100).toStringAsFixed(2)}'),
                    Text(
                      'Total: ${total.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 80), // give bottom space for button
            ],
          ),
        ),
      ),

      floatingActionButton: Padding(
        padding: const EdgeInsets.only(left: 5, bottom: 70), // move it left & above bottom bar
        child: Align(
          alignment: Alignment.bottomLeft,
          child: FloatingActionButton.extended(
            onPressed: _addItem,
            icon: const Icon(Icons.add),
            label: const Text("Add Item"),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startDocked,

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: SizedBox(
                  height: 47, // uniform height
                  child: ElevatedButton.icon(
                    onPressed: _saveAndPdfAndShare,
                    icon: const Icon(Icons.picture_as_pdf, size: 18),
                    label: const Text('Share', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _printInvoice,
                    icon: const Icon(Icons.print, size: 20),
                    label: const Text('Print', style: TextStyle(fontSize: 14)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _saveDraft,
                    icon: const Icon(Icons.save, size: 20),
                    label: const Text('Save Draft', style: TextStyle(fontSize: 14)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line {
  String description;
  double unitPrice;
  int quantity;
  _Line({
    required this.description,
    required this.unitPrice,
    required this.quantity,
  });
  double get lineTotal => unitPrice * quantity;
}
