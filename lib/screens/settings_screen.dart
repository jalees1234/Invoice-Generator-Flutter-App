import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _businessName = TextEditingController(text: 'Al Haseeb Traders');
  final _phone = TextEditingController(text: '03077220217');
  final _address = TextEditingController(text: '58 McLeod Road, Lahore');
  final _prefix = TextEditingController(text: '2025-09-INV-');
  final _nextSeq = TextEditingController(text: '1');
  String? _logoPath;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final db = await AppDatabase.instance();
    final rows = await db.query('settings', where: 'id=1');
    if (rows.isNotEmpty) {
      final s = rows.first;
      _businessName.text = (s['business_name'] ?? '') as String;
      _phone.text = (s['phone'] ?? '') as String;
      _address.text = (s['address'] ?? '') as String;
      _prefix.text = (s['invoice_prefix'] ?? '') as String;
      _nextSeq.text = (s['next_seq'] ?? 1).toString();
      _logoPath = s['logo_path'] as String?;
      setState(() {});
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final db = await AppDatabase.instance();
    await db.update('settings', {
      'business_name': _businessName.text,
      'phone': _phone.text,
      'address': _address.text,
      'invoice_prefix': _prefix.text,
      'next_seq': int.tryParse(_nextSeq.text) ?? 1,
      'logo_path': _logoPath,
    }, where: 'id=1');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved')));
    }
  }

  Future<void> _pickLogo() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    if (result != null && result.files.single.path != null) {
      setState(() {
        _logoPath = result.files.single.path!;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(controller: _businessName, decoration: const InputDecoration(labelText: 'Business Name'), validator: (v)=>v==null||v.isEmpty?'Required':null),
              TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone'), validator: (v)=>v==null||v.isEmpty?'Required':null),
              TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Address'), validator: (v)=>v==null||v.isEmpty?'Required':null),
              const SizedBox(height: 12),
              TextFormField(controller: _prefix, decoration: const InputDecoration(labelText: 'Invoice Prefix (e.g., 2025-09-INV-)'), validator: (v)=>v==null||v.isEmpty?'Required':null),
              TextFormField(controller: _nextSeq, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Next Sequence Number'), validator: (v)=>v==null||v.isEmpty?'Required':null),
              const SizedBox(height: 12),
              Row(
                children: [
                  ElevatedButton.icon(onPressed: _pickLogo, icon: const Icon(Icons.image), label: const Text('Pick Logo (PNG/JPG)')),
                  const SizedBox(width: 12),
                  if (_logoPath != null) Expanded(child: Text(_logoPath!, overflow: TextOverflow.ellipsis)),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save')),
            ],
          ),
        ),
      ),
    );
  }
}
