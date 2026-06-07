import 'package:flutter/material.dart';
import '../db/database.dart';

class ManageCustomerScreen extends StatefulWidget {
  const ManageCustomerScreen({super.key});

  @override
  State<ManageCustomerScreen> createState() => _ManageCustomerScreenState();
}

class _ManageCustomerScreenState extends State<ManageCustomerScreen> {
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    final db = await AppDatabase.instance();
    final data = await db.query('customers', orderBy: 'name ASC');
    setState(() {
      _customers = data;
    });
  }

  Future<void> _deleteCustomer(int id) async {
    final db = await AppDatabase.instance();
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
    _loadCustomers();
  }

  Future<void> _showCustomerDialog({Map<String, dynamic>? customer}) async {
    final nameController =
    TextEditingController(text: customer != null ? customer['name'] : '');
    final phoneController =
    TextEditingController(text: customer != null ? customer['phone'] : '');
    final addressController =
    TextEditingController(text: customer != null ? customer['address'] : '');
    final discountController = TextEditingController(
        text: customer != null ? (customer['discount_percent']?.toString() ?? '') : '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(customer == null ? 'Add Customer' : 'Edit Customer'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              TextField(
                controller: addressController,
                decoration: const InputDecoration(labelText: 'Address'),
              ),
              TextField(
                controller: discountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Discount %'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final db = await AppDatabase.instance();
              final values = {
                'name': nameController.text,
                'phone': phoneController.text,
                'address': addressController.text,
                'discount_percent':
                double.tryParse(discountController.text) ?? 0,
              };
              if (customer == null) {
                await db.insert('customers', values);
              } else {
                await db.update(
                  'customers',
                  values,
                  where: 'id = ?',
                  whereArgs: [customer['id']],
                );
              }
              Navigator.pop(ctx);
              _loadCustomers();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Customers'),
      ),
      body: _customers.isEmpty
          ? const Center(child: Text('No customers saved yet'))
          : ListView.builder(
        itemCount: _customers.length,
        itemBuilder: (ctx, i) {
          final c = _customers[i];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(c['name'] ?? ''),
              subtitle: Text(
                '${c['phone'] ?? ''}\n${c['address'] ?? ''}\nDiscount: ${c['discount_percent'] ?? 0}%',
              ),
              isThreeLine: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () => _showCustomerDialog(customer: c),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => _deleteCustomer(c['id']),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCustomerDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
