import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfService {
  /// Creates an invoice PDF with improved design.
  static Future<String> createInvoicePdf({
    required String businessName,
    required String phone,
    required String address,
    String? logoPath,
    required String invoiceNumber,
    required DateTime date,
    required String? customerName,
    required String? customerPhone,
    required List<Map<String, dynamic>> lines, // description, qty, unitPrice, lineTotal
    required double subTotal,
    required double discountPercent,
    required double total,

    /// 👇 new parameter to choose page size
    String format = "A4",
  }) async {
    final doc = pw.Document();
    final helv = pw.Font.helvetica();
    final helvBold = pw.Font.helveticaBold();

    pw.ImageProvider? logo;
    if (logoPath != null && logoPath.isNotEmpty) {
      final file = File(logoPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        logo = pw.MemoryImage(bytes);
      }
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(date);

    // 👇 Decide page size
    PdfPageFormat pageFormat;
    switch (format) {
      case "Letter":
        pageFormat = PdfPageFormat.letter;
        break;
      case "Thermal":
      // 80mm width ≈ 226.77 points, unlimited height
        pageFormat = PdfPageFormat(80 * PdfPageFormat.mm, double.infinity,
            marginAll: 5); // compact margins for receipts
        break;
      default:
        pageFormat = PdfPageFormat.a4;
    }

    if (format == "Thermal") {
      // 👇 Compact receipt layout
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logo != null)
                pw.Center(child: pw.Image(logo, width: 60, height: 60)),
              pw.Center(
                child: pw.Text(businessName,
                    style: pw.TextStyle(font: helvBold, fontSize: 14)),
              ),
              pw.Center(child: pw.Text(address, textAlign: pw.TextAlign.center)),
              pw.Center(child: pw.Text('Phone: $phone')),
              pw.SizedBox(height: 10),

              pw.Text("Invoice: $invoiceNumber"),
              pw.Text("Date: $dateStr"),
              pw.Text("Customer: ${customerName ?? "Walk-in"}"),
              if (customerPhone != null && customerPhone.isNotEmpty)
                pw.Text("Phone: $customerPhone"),
              pw.Divider(),

              // Items
              // Items
              ...lines.map(
                    (e) {
                  final desc = e['description'] as String;
                  final qty = e['qty'] as int;
                  final unitPrice = e['unitPrice'] as double;
                  final lineTotal = e['lineTotal'] as double;

                  return pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(desc, style: pw.TextStyle(fontSize: 8)),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text("$qty x ${unitPrice.toStringAsFixed(2)}",
                              style: pw.TextStyle(fontSize: 8)),
                          pw.Text("= ${lineTotal.toStringAsFixed(2)}",
                              style: pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                    ],
                  );
                },
              ),

              pw.Divider(),

              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text("Subtotal"),
                  pw.Text(subTotal.toStringAsFixed(2)),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text("Discount (${discountPercent.toStringAsFixed(0)}%)"),
                  pw.Text((subTotal * discountPercent / 100).toStringAsFixed(2)),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text("TOTAL", style: pw.TextStyle(font: helvBold)),
                  pw.Text(total.toStringAsFixed(2),
                      style: pw.TextStyle(font: helvBold)),
                ],
              ),
              pw.SizedBox(height: 10),

              pw.Center(child: pw.Text("Thank you!", style: pw.TextStyle(fontSize: 10))),
            ],
          ),
        ),
      );
    } else {
      // 👇 Keep your full A4/Letter invoice layout

      doc.addPage(
        pw.MultiPage(
          pageTheme: pw.PageTheme(
            pageFormat: pageFormat,
            theme: pw.ThemeData.withFont(base: helv, bold: helvBold),
            margin: const pw.EdgeInsets.all(24),
          ),
          build: (ctx) =>
          [
            // Header
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(businessName,
                        style: pw.TextStyle(font: helvBold, fontSize: 18)),
                    pw.SizedBox(height: 4),
                    pw.Text(address),
                    pw.Text('Phone: $phone'),
                  ],
                ),
                if (logo != null)
                  pw.Container(width: 80, height: 80, child: pw.Image(logo)),
              ],
            ),
            pw.SizedBox(height: 20),

            // Invoice + Customer
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('INVOICE',
                        style: pw.TextStyle(font: helvBold, fontSize: 16)),
                    pw.SizedBox(height: 4),
                    pw.Text('No: $invoiceNumber'),
                    pw.Text('Date: $dateStr'),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Bill To', style: pw.TextStyle(font: helvBold)),
                    pw.Text(customerName ?? 'Walk-in Customer'),
                    if (customerPhone != null && customerPhone.isNotEmpty)
                      pw.Text(customerPhone),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 20),

            // Items Table
            pw.Table(
              border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
              columnWidths: {
                0: const pw.FlexColumnWidth(5),
                1: const pw.FlexColumnWidth(2),
                2: const pw.FlexColumnWidth(2),
                3: const pw.FlexColumnWidth(2),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                  children: [
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Description',
                            style: pw.TextStyle(font: helvBold))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Qty',
                            style: pw.TextStyle(font: helvBold))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Unit Price',
                            style: pw.TextStyle(font: helvBold))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Line Total',
                            style: pw.TextStyle(font: helvBold))),
                  ],
                ),
                ...lines.map(
                      (e) =>
                      pw.TableRow(
                        children: [
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(e['description'] as String)),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text((e['qty']).toString())),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(
                                  (e['unitPrice']).toStringAsFixed(2))),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(
                                  (e['lineTotal']).toStringAsFixed(2))),
                        ],
                      ),
                ),
              ],
            ),
            pw.SizedBox(height: 20),

            // Totals Section
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Container(
                  width: 250,
                  child: pw.Table(
                    border: pw.TableBorder.all(
                        width: 0.5, color: PdfColors.grey700),
                    children: [
                      pw.TableRow(children: [
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text('Subtotal')),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(subTotal.toStringAsFixed(2))),
                      ]),
                      pw.TableRow(children: [
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                                'Discount (${discountPercent.toStringAsFixed(
                                    2)}%)')),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                                (subTotal * discountPercent / 100)
                                    .toStringAsFixed(2))),
                      ]),
                      pw.TableRow(
                        decoration:
                        const pw.BoxDecoration(color: PdfColors.grey200),
                        children: [
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text('TOTAL',
                                  style: pw.TextStyle(font: helvBold))),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Text(total.toStringAsFixed(2),
                                  style: pw.TextStyle(font: helvBold))),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 20),

            pw.Divider(),
            pw.Text('Thank you for your business!',
                style: pw.TextStyle(font: helv)),
          ],
        ),
      );
    }
    final dir = await getApplicationDocumentsDirectory();
    final filename = 'invoice_' + invoiceNumber.replaceAll('/', '-') + '.pdf';
    final filePath = p.join(dir.path, filename);
    final file = File(filePath);
    await file.writeAsBytes(await doc.save());
    return filePath;
  }
}
