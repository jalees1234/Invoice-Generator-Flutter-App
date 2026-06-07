import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database.dart';

class InventoryImportScreen extends StatefulWidget {
  const InventoryImportScreen({super.key});

  @override
  State<InventoryImportScreen> createState() => _InventoryImportScreenState();
}

class _InventoryImportScreenState extends State<InventoryImportScreen> {
  final _company = TextEditingController();
  final _name = TextEditingController();
  final _model = TextEditingController();
  final _price = TextEditingController();
  final _scheme = TextEditingController();
  final _category = TextEditingController();
  final _type = TextEditingController();
  final _srNo = TextEditingController();
  final _notes = TextEditingController();

  Future<void> _importExcel() async {
    // 🔹 Ask which company this file belongs to
    final companyName = await showDialog<String>(
      context: context,
      barrierDismissible: false, // prevent closing without input
      builder: (ctx) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: const Text("Select Company"),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: "Company Name"),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, ""), // return empty string if cancel
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                final text = ctrl.text.trim();
                if (text.isNotEmpty) {
                  Navigator.pop(ctx, text); // ✅ only return non-empty name
                }
              },
              child: const Text("OK"),
            ),
          ],
        );
      },
    );

    if (companyName == null || companyName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Import cancelled — company name required")),
      );
      return;
    }


    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );

    if (result == null || result.files.single.path == null) return;

    final file = File(result.files.single.path!);
    final excel = Excel.decodeBytes(await file.readAsBytes());

    int inserted = 0, updated = 0;

    for (final sheetName in excel.tables.keys) {
      final sheet = excel.tables[sheetName]!;
      if (sheet.maxRows < 2) continue;

      final headers = sheet
          .row(0)
          .map((cell) => (cell?.value ?? '').toString().trim().toLowerCase())
          .toList();

      // Column indexes
      final idxSr = headers.indexOf('sr #');
      final idxDesc = headers.indexOf('english description');
      final idxModel = headers.indexOf('model');
      final idxPrice = headers.indexOf('price');
      final idxScheme = headers.indexOf('scheme');
      final idxCategory = headers.indexOf('category');
      final idxType = headers.indexOf('type');
      final idxNotes = headers.indexOf('notes');

      for (int r = 1; r < sheet.maxRows; r++) {
        final row = sheet.row(r);

        String getCell(int idx) =>
            (idx >= 0 && idx < row.length) ? (row[idx]?.value ?? '').toString() : '';

        final sr = getCell(idxSr);
        final desc = getCell(idxDesc);
        final model = getCell(idxModel);
        final scheme = getCell(idxScheme);
        final category = getCell(idxCategory);
        final type = getCell(idxType);
        final notes = getCell(idxNotes);

        double price = 0.0;
        if (idxPrice >= 0 && idxPrice < row.length) {
          final v = row[idxPrice]?.value;
          if (v is num) {
            price = (v as num).toDouble(); // safe cast
          } else if (v != null) {
            price = double.tryParse(v.toString()) ?? 0.0;
          } else {
            price = 0.0;
          }
        }

        final data = {
          'company': companyName, // ✅ fixed column name
          'sr_no': sr,
          'english_description': desc,
          'model': model,
          'price': price,
          'scheme': scheme,
          'category': category,
          'type': type,
          'notes': notes,
        };

        await AppDatabase.insertOrUpdateItem(data);

        if (desc.isNotEmpty && model.isNotEmpty) {
          updated++; // if existing, updated
        } else {
          inserted++; // new
        }
      }
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Import done for $companyName. Inserted: $inserted, Updated: $updated')),
    );

    setState(() {});
  }


  Future<void> _saveManual() async {
    final db = await AppDatabase.instance();
    await db.insert('items', {
      'company': _company.text,
      'sr_no': _srNo.text,
      'english_description': _name.text,
      'model': _model.text,
      'price': double.tryParse(_price.text) ?? 0.0,
      'scheme': _scheme.text,
      'category': _category.text,
      'type': _type.text,
      'notes': _notes.text,
    });
    for (final c in [_company,_srNo,_name,_model,_price,_scheme,_category,_type,_notes]) c.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item saved')));
      setState(() {});
    }
  }

  String _searchQuery = "";

  Future<List<Map<String, Object?>>> _listItems(String search) async {
    final db = await AppDatabase.instance();
    if (search.isNotEmpty) {
      return db.query(
        'items',
        where: 'english_description LIKE ? OR model LIKE ? OR company LIKE ?',
        whereArgs: ['%$search%', '%$search%', '%$search%'],
        orderBy: 'english_description ASC',
      );
    }
    return db.query('items', orderBy: 'english_description ASC', limit: 200);
  }

  Future<void> _deleteItem(int id) async {
    final db = await AppDatabase.instance();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Confirm Delete"),
        content: const Text("Are you sure you want to delete this item?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Cancel")),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text("Delete")),
        ],
      ),
    );
    if (confirm == true) {
      await db.delete('items', where: 'id=?', whereArgs: [id]);
      if (mounted) setState(() {});
    }
  }

  Future<void> _editItemDialog(Map<String, Object?> item) async {
    final companyCtrl = TextEditingController(text: item['company'] as String? ?? '');
    final nameCtrl = TextEditingController(text: item['english_description'] as String? ?? '');
    final modelCtrl = TextEditingController(text: item['model'] as String? ?? '');
    final priceCtrl = TextEditingController(text: (item['price'] ?? '').toString());
    final categoryCtrl = TextEditingController(text: item['category'] as String? ?? '');
    final typeCtrl = TextEditingController(text: item['type'] as String? ?? '');
    final schemeCtrl = TextEditingController(text: item['scheme'] as String? ?? '');
    final notesCtrl = TextEditingController(text: item['notes'] as String? ?? '');

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Item"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: companyCtrl, decoration: const InputDecoration(labelText: "Company")),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: "Description")),
              TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: "Model")),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "Price")),
              TextField(controller: categoryCtrl, decoration: const InputDecoration(labelText: "Category")),
              TextField(controller: typeCtrl, decoration: const InputDecoration(labelText: "Type")),
              TextField(controller: schemeCtrl, decoration: const InputDecoration(labelText: "Scheme")),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: "Notes")),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              final db = await AppDatabase.instance();
              await db.update(
                'items',
                {
                  'company': companyCtrl.text,
                  'english_description': nameCtrl.text,
                  'model': modelCtrl.text,
                  'price': double.tryParse(priceCtrl.text) ?? 0.0,
                  'category': categoryCtrl.text,
                  'type': typeCtrl.text,
                  'scheme': schemeCtrl.text,
                  'notes': notesCtrl.text,
                },
                where: 'id=?',
                whereArgs: [item['id']],
              );
              if (mounted) setState(() {});
              Navigator.pop(context);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inventory')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ElevatedButton.icon(onPressed: _importExcel, icon: const Icon(Icons.file_upload), label: const Text('Import Excel (.xlsx)')),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Add Item Manually', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12, runSpacing: 12,
              children: [
                SizedBox(width: 200, child: TextField(controller: _company, decoration: const InputDecoration(labelText: 'Company'))),
                SizedBox(width: 150, child: TextField(controller: _srNo, decoration: const InputDecoration(labelText: 'SR #'))),
                SizedBox(width: 300, child: TextField(controller: _name, decoration: const InputDecoration(labelText: 'ENGLISH DESCRIPTION'))),
                SizedBox(width: 180, child: TextField(controller: _model, decoration: const InputDecoration(labelText: 'MODEL'))),
                SizedBox(width: 140, child: TextField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price'))),
                SizedBox(width: 160, child: TextField(controller: _scheme, decoration: const InputDecoration(labelText: 'Scheme'))),
                SizedBox(width: 200, child: TextField(controller: _category, decoration: const InputDecoration(labelText: 'Category'))),
                SizedBox(width: 160, child: TextField(controller: _type, decoration: const InputDecoration(labelText: 'Type'))),
                SizedBox(width: 300, child: TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes'))),
                ElevatedButton(onPressed: _saveManual, child: const Text('Save Item')),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Preview & Manage Items:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),

            TextField(
              decoration: const InputDecoration(
                labelText: 'Search by description, model or company',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
            ),
            const SizedBox(height: 12),

            FutureBuilder(
              future: _listItems(_searchQuery),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final rows = snapshot.data!;
                if (rows.isEmpty) return const Text("No items found");

                return SizedBox(
                  height: 500,
                  child: ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final r = rows[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        child: ListTile(
                          title: Text(r['english_description']?.toString() ?? ''),
                          subtitle: Text("Company: ${r['company'] ?? ''} | Model: ${r['model'] ?? ''}"),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(((r['price'] ?? 0) as num).toStringAsFixed(2)),
                              IconButton(
                                icon: const Icon(Icons.edit, color: Colors.blue),
                                onPressed: () => _editItemDialog(r),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),
                                onPressed: () => _deleteItem(r['id'] as int),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
