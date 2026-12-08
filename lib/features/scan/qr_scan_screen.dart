import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';

/// يرجّع نص الـ QR. الاتصال كله بيبدأ من هنا، من غير كتابة.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({
    super.key,
    required this.title,
    required this.hint,
  });

  final String title;
  final String hint;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  var _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final code = capture.barcodes.firstOrNull?.rawValue?.trim();
    if (code == null || code.isEmpty) return;
    _handled = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          MobileScanner(onDetect: _onDetect),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () async {
                  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
                  if (file == null || !context.mounted) return;
                  final capture = await MobileScannerController().analyzeImage(file.path);
                  final code = capture?.barcodes.firstOrNull?.rawValue?.trim();
                  if (!context.mounted || code == null || code.isEmpty) return;
                  Navigator.of(context).pop(code);
                },
                icon: const Icon(Icons.photo_outlined),
                label: Text(ZcLang.of(context).t('qrFromPhoto')),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ZcColors.card.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ZcColors.line),
              ),
              child: Text(
                widget.hint,
                textAlign: TextAlign.center,
                style: const TextStyle(color: ZcColors.text, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
