import 'dart:io';
import 'package:share_plus/share_plus.dart';

class WhatsAppUtil {
  /// Shares the given PDF file path to WhatsApp (Android).
  /// On Windows, it will open the system share dialog.
  static Future<void> sharePdf(String filePath) async {
    final xFile = XFile(filePath, mimeType: 'application/pdf');
    await Share.shareXFiles([xFile], text: 'Invoice from Al Haseeb Traders');
  }
}
