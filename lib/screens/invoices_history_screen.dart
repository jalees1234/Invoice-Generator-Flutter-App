import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

import '../db/database.dart';
import 'invoice_editor_screen.dart';
import '../utils/pdf_service.dart'; // <-- make sure you have this
import 'package:printing/printing.dart'; // <-- for print

class InvoicesHistoryScreen extends StatefulWidget {
  const InvoicesHistoryScreen({super.key});

  @override
  State<InvoicesHistoryScreen> createState() => _InvoicesHistoryScreenState();
}

class _InvoicesHistoryScreenState extends State<InvoicesHistoryScreen> {
  List<Map<String, dynamic>> _invoices = [];
  String _filter = "All";

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    final db = await AppDatabase.instance();

    final now = DateTime.now();
    String whereSql = '';
    List<Object?> args = [];

    if (_filter == "Today") {
      whereSql = "WHERE i.date_iso = ?";
      args = [DateFormat('yyyy-MM-dd').format(now)];
    } else if (_filter == "This Month") {
      final monthStart = DateTime(now.year, now.month, 1);
      final monthEnd = DateTime(now.year, now.month + 1, 0);
      whereSql = "WHERE i.date_iso BETWEEN ? AND ?";
      args = [
        DateFormat('yyyy-MM-dd').format(monthStart),
        DateFormat('yyyy-MM-dd').format(monthEnd),
      ];
    } else if (_filter == "Drafts Only") {
      whereSql = "WHERE i.status = ?";
      args = ["draft"];
    } else if (_filter == "Final Only") {
      whereSql = "WHERE i.status = ?";
      args = ["final"];
    }

    final sql = '''
    SELECT
  i.*,
  i.number AS number,   -- ✅ use existing column
  COALESCE(i.customer_name, c.name)  AS customer_name,
  COALESCE(i.customer_phone, c.phone) AS customer_phone

FROM invoices i
LEFT JOIN customers c ON c.id = i.customer_id
$whereSql
ORDER BY i.date_iso DESC, i.id DESC
  ''';

    final result = await db.rawQuery(sql, args);
    setState(() { _invoices = result.cast<Map<String, dynamic>>(); });
  }

  String _formatDate(String dateIso) {
    try {
      final d = DateTime.parse(dateIso);
      return DateFormat('dd MMM yyyy').format(d);
    } catch (e) {
      return dateIso;
    }
  }

  Future<void> _deleteInvoice(int id) async {
    await AppDatabase.deleteInvoice(id);
    _loadInvoices();
  }

  Future<void> _exportInvoiceAsPdf(Map<String, dynamic> inv) async {
    final db = await AppDatabase.instance();
    final settings = (await db.query('settings', where: 'id=1')).first;
    final items = await AppDatabase.getInvoiceItems(inv['id'] as int);

    // ✅ Ensure invoice is saved as FINAL and number increments
    final nextNumber = inv['number'] ?? await AppDatabase.getNextInvoiceNumber();

    await AppDatabase.saveInvoice( // ✅ call directly on AppDatabase
      id: inv['id'],
      invoiceNumber: nextNumber,
      dateIso: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      customerId: inv['customer_id'],
      customerName: inv['customer_name'],
      customerPhone: inv['customer_phone'],
      status: 'final',
      subTotal: inv['sub_total'],
      discountPercent: inv['discount_percent'],
      total: inv['total'],
    );

    final pdfPath = await PdfService.createInvoicePdf(
      businessName: (settings['business_name'] ?? '') as String,
      phone: (settings['phone'] ?? '') as String,
      address: (settings['address'] ?? '') as String,
      logoPath: settings['logo_path'] as String?,
      invoiceNumber: nextNumber.toString(),
      date: DateTime.now(),
      customerName: inv['customer_name'] as String? ?? "",
      customerPhone: inv['customer_phone'] as String? ?? "",
      lines: items
          .map((e) => {
        'description': e['description'],
        'qty': e['quantity'],
        'unitPrice': e['unit_price'],
        'lineTotal': e['line_total'],
      })
          .toList(),
      subTotal: inv['sub_total'] as double,
      discountPercent: inv['discount_percent'] as double,
      total: inv['total'] as double,
    );

    final file = File(pdfPath);

    // ✅ Refresh list so invoice appears in history
    _loadInvoices();

    await Share.shareXFiles([XFile(file.path)], text: "Invoice #$nextNumber");
  }

  Future<void> _printInvoice(Map<String, dynamic> inv) async {
    final db = await AppDatabase.instance();
    final settings = (await db.query('settings', where: 'id=1')).first;
    final items = await AppDatabase.getInvoiceItems(inv['id'] as int);

    // ✅ Ensure invoice is saved as FINAL and number increments
    final nextNumber = inv['number'] ?? await AppDatabase.getNextInvoiceNumber();

    await AppDatabase.saveInvoice( // ✅ same fix here
      id: inv['id'],
      invoiceNumber: nextNumber,
      dateIso: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      customerId: inv['customer_id'],
      customerName: inv['customer_name'],
      customerPhone: inv['customer_phone'],
      status: 'final',
      subTotal: inv['sub_total'],
      discountPercent: inv['discount_percent'],
      total: inv['total'],
    );

    final pdfPath = await PdfService.createInvoicePdf(
      businessName: (settings['business_name'] ?? '') as String,
      phone: (settings['phone'] ?? '') as String,
      address: (settings['address'] ?? '') as String,
      logoPath: settings['logo_path'] as String?,
      invoiceNumber: nextNumber.toString(),
      date: DateTime.now(),
      customerName: inv['customer_name'] as String? ?? "",
      customerPhone: inv['customer_phone'] as String? ?? "",
      lines: items
          .map((e) => {
        'description': e['description'],
        'qty': e['quantity'],
        'unitPrice': e['unit_price'],
        'lineTotal': e['line_total'],
      })
          .toList(),
      subTotal: inv['sub_total'] as double,
      discountPercent: inv['discount_percent'] as double,
      total: inv['total'] as double,
    );

    final file = File(pdfPath);

    // ✅ Refresh list so invoice appears in history
    _loadInvoices();

    await Printing.layoutPdf(onLayout: (_) async => file.readAsBytesSync());
  }


  void _showInvoiceOptions(Map<String, dynamic> inv) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true, // ✅ ensures not hidden by nav bar
      isScrollControlled: true, // ✅ makes it scrollable if needed
      builder: (context) {
        return SafeArea( // ✅ adds padding automatically
            child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text("Edit"),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InvoiceEditorScreen(invoiceId: inv['id'] as int),
                  ),
                ).then((_) => _loadInvoices());
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text("Delete"),
              onTap: () {
                Navigator.pop(context);
                _deleteInvoice(inv['id'] as int);
              },
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf),
              title: const Text("Save/Send as PDF"),
              onTap: () {
                Navigator.pop(context);
                _exportInvoiceAsPdf(inv);
              },
            ),
            ListTile(
              leading: const Icon(Icons.print),
              title: const Text("Print"),
              onTap: () {
                Navigator.pop(context);
                _printInvoice(inv);
              },
            ),
          ],
            ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Invoice History"),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              setState(() {
                _filter = value;
              });
              _loadInvoices();
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: "All", child: Text("All")),
              const PopupMenuItem(value: "Today", child: Text("Today")),
              const PopupMenuItem(value: "This Month", child: Text("This Month")),
              const PopupMenuItem(value: "Drafts Only", child: Text("Drafts Only")),
              const PopupMenuItem(value: "Final Only", child: Text("Final Only")),
            ],
          )
        ],
      ),
      body: _invoices.isEmpty
          ? const Center(child: Text("No invoices found"))
          : ListView.builder(
        itemCount: _invoices.length,
        itemBuilder: (context, i) {
          final inv = _invoices[i];
          final status = inv['status'] ?? 'final';
          return ListTile(
            leading: Icon(
              status == 'draft' ? Icons.edit : Icons.receipt_long,
              color: status == 'draft' ? Colors.orange : Colors.green,
            ),
            title: Text("Invoice #${inv['number']}"),
            subtitle: Text(
              '${inv['customer_name'] ?? ''} ${inv['customer_phone'] ?? ''}\n${_formatDate(inv['date_iso'] as String)}',
              maxLines: 2,
            ),
            trailing: IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _showInvoiceOptions(inv),
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => InvoiceEditorScreen(
                    invoiceId: inv['id'] as int,
                  ),
                ),
              ).then((_) => _loadInvoices());
            },
          );
        },
      ),
    );
  }
}
