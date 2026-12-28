import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class PaymentScanner extends StatefulWidget {
  const PaymentScanner({super.key, this.product = false});
  final bool product;
  @override
  State<PaymentScanner> createState() => _ScanState();
}

class _ScanState extends State<PaymentScanner> {
  late final MobileScannerController camera;
  bool detected = false;
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      MobileScannerPlatform.instance
        ..setWebBarcodeReader(WebBarcodeReader.zxingJs)
        ..setBarcodeLibraryScriptUrl(
          Uri.base.resolve('vendor/zxing.min.js').toString(),
        );
    }
    camera = MobileScannerController(
      formats: widget.product ? [BarcodeFormat.all] : [BarcodeFormat.qrCode],
    );
  }

  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  Future<void> control(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This camera does not support that control.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.product ? 'Scan product barcode' : 'Scan FINsight QR'),
      actions: [
        IconButton(
          tooltip: 'Switch camera',
          onPressed: () => control(() => camera.switchCamera()),
          icon: const Icon(Icons.cameraswitch_outlined),
        ),
        ValueListenableBuilder(
          valueListenable: camera,
          builder: (context, state, _) => IconButton(
            tooltip: 'Toggle torch',
            onPressed: state.torchState == TorchState.unavailable
                ? null
                : () => control(camera.toggleTorch),
            icon: Icon(
              state.torchState == TorchState.on
                  ? Icons.flash_on
                  : Icons.flash_off,
            ),
          ),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                MobileScanner(
                  controller: camera,
                  onDetect: (capture) {
                    final code = capture.barcodes.firstOrNull?.rawValue;
                    if (!detected &&
                        code != null &&
                        mounted &&
                        ModalRoute.of(context)?.isCurrent == true) {
                      detected = true;
                      Navigator.pop(context, code);
                    }
                  },
                  errorBuilder: (context, error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(35),
                      child: Text(
                        error.errorCode ==
                                MobileScannerErrorCode.permissionDenied
                            ? 'Allow camera access in settings, then reopen Scan. You can also type the code manually.'
                            : 'Camera unavailable. Use HTTPS or localhost and check camera permissions, or type the code manually.',
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: FractionallySizedBox(
                    widthFactor: .74,
                    heightFactor: .74,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 3),
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              widget.product
                  ? 'Centre the barcode. Review the matching product before adding it.'
                  : 'Centre the FINsight code inside the frame. Scanning only checks a request.',
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel scan'),
          ),
        ],
      ),
    ),
  );
}
