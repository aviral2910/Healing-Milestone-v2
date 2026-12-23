import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

class QRScanScreen extends StatefulWidget {
  final String targetId;
  final String targetType;
  const QRScanScreen({super.key, required this.targetId, required this.targetType});

  @override
  State<QRScanScreen> createState() => _QRScanScreenState();
}

class _QRScanScreenState extends State<QRScanScreen> {
  bool _isProcessing = false;

  void _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      if (barcode.rawValue != null) {
        String? sessionId;
        final rawVal = barcode.rawValue!.trim();
        if (rawVal.contains('session=')) {
          final uri = Uri.tryParse(rawVal);
          sessionId = uri?.queryParameters['session']?.trim();
        } else if (RegExp(r'^[A-Za-z0-9_-]{12,64}$').hasMatch(rawVal)) {
          sessionId = rawVal;
        }

        if (sessionId != null &&
            RegExp(r'^[A-Za-z0-9_-]{12,64}$').hasMatch(sessionId)) {
          setState(() {
            _isProcessing = true;
          });
          
          try {
          
          await FirebaseFirestore.instance
              .collection('qr_sessions')
              .doc(sessionId)
              .set({
            'target_id': widget.targetId,
            'target_type': widget.targetType,
            'status': 'linked',
          }, SetOptions(merge: true));

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Synced to Web Successfully!'),
                backgroundColor: Colors.green,
              ),
            );
            context.pop(); // Go back to snapshot screen
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Sync failed: $e')),
            );
            setState(() {
              _isProcessing = false;
            });
          }
        }
        break; // Only process one barcode
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Web QR'),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
          ),
          // A nice scanning overlay with a clear cutout
          ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.black.withValues(alpha: 0.7),
              BlendMode.srcOut,
            ),
            child: Stack(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                  ),
                ),
                Center(
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      color: Colors.black, // This part becomes transparent due to srcOut
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.yellowAccent, width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Text(
                'Point camera at healingmilestones.in/web',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  shadows: [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ]
                ),
              ),
            ),
          ),
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.7),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.yellow),
                    SizedBox(height: 16),
                    Text('Syncing to Web...', style: TextStyle(color: Colors.white, fontSize: 18)),
                  ],
                ),
              ),
            )
        ],
      ),
    );
  }
}
