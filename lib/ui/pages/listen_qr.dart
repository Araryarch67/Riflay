import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../widgets/top_bar_surface.dart';

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../platform/background.dart';
import '../../platform/host.dart';
import '../../services/listen_together/qr_code.dart';
import '../../services/language.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';

/// Displays a room code that another Riflay can scan to join.
class ListenQrDialog extends StatelessWidget {
  const ListenQrDialog({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(tr.sessionQr),
    width: 328,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        QrImageView(
          data: listenQrPayload(code),
          backgroundColor: Colors.white,
          padding: const EdgeInsets.all(16),
          semanticsLabel: tr.sessionQrSemantics,
        ),
        const SizedBox(height: 16),
        Text(code, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(tr.sessionQrHowTo),
      ],
    ),
    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr.close))],
  );
}

/// Camera scanning on supported devices; QR image import also works on desktops.
class ListenQrScanner extends StatefulWidget {
  const ListenQrScanner({super.key, this.parse = listenCodeFromQr, this.invalidMessage});

  /// What a scanned text means to the caller: the value to return, or null when it isn't theirs. Riflay Connect
  /// scans its own pairing links with this.
  final String? Function(String text) parse;

  /// Said when a QR was read but [parse] refused it; Listen together's own words when null.
  final String Function()? invalidMessage;

  @override
  State<ListenQrScanner> createState() => _ListenQrScannerState();
}

class _ListenQrScannerState extends State<ListenQrScanner> {
  bool _done = false;
  bool _readingImage = false;
  String? _error;

  bool get _camera => Host.isAndroid || Host.isIOS || Host.isMacOS;

  void _read(Iterable<String?> values) {
    if (_done || !mounted) return;
    if (values.isEmpty) return;
    for (final value in values) {
      final code = value == null ? null : widget.parse(value);
      if (code != null) {
        _done = true;
        Navigator.of(context).pop(code);
        return;
      }
    }
    setState(() => _error = widget.invalidMessage?.call() ?? tr.notASessionQr);
  }

  Future<void> _image() async {
    setState(() {
      _readingImage = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      if (!mounted || _done || picked.isEmpty) return;
      final bytes = await picked.single.readAsBytes();
      final code = await inBackground(() => qrTextFromImage(bytes));
      if (!mounted || _done) return;
      if (code == null) {
        setState(() => _error = tr.noSessionInImage);
      } else {
        _read([code]);
      }
    } catch (e) {
      debugPrint('Listen together: QR image: $e');
      if (mounted) setState(() => _error = tr.couldntReadImage);
    } finally {
      if (mounted) setState(() => _readingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: RiflayAppBar(title: Text(tr.scanQr)),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _camera
                ? MobileScanner(
                    onDetect: (capture) => _read(
                      capture.barcodes
                          .where((barcode) => barcode.format == BarcodeFormat.qrCode)
                          .map((barcode) => barcode.rawValue),
                    ),
                    errorBuilder: (context, error) => Center(
                      child: Padding(padding: EdgeInsets.all(24), child: Text(tr.cameraUnavailable)),
                    ),
                  )
                : Center(
                    child: Padding(padding: EdgeInsets.all(24), child: Text(tr.openQrImageToJoin)),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_camera) Text(tr.pointCamera),
                if (_error != null) ...[const SizedBox(height: 8), Semantics(liveRegion: true, child: Text(_error!))],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _readingImage ? null : _image,
                  icon: const AppIcon(Icons.image_outlined),
                  label: Text(_readingImage ? tr.readingImage : tr.openQrImage),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
