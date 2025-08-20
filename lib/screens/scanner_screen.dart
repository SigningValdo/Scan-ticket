import 'package:eticket/auth.dart';
import 'package:eticket/client.dart';
import 'package:eticket/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'dart:convert';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    // Auto-start camera
    torchEnabled: false,
  );
  bool _isLoading = false;
  bool _isFlashOn = false;

  @override
  void reassemble() {
    super.reassemble();
    // Pause and resume to refresh the camera on hot reload
    controller.stop();
    controller.start();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isLoading) return;
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;
    final code = barcodes.first.rawValue;
    if (code == null) return;
    _handleQRCode(code);
  }

  Future<void> _handleQRCode(qrCode) async {
    setState(() {
      _isLoading = true;
    });

    print("Pauloooo>>>> $qrCode");
    final http = HttpClientWithCookies();

    // Pause la caméra pendant le traitement
    await controller.stop();

    final response = await http.post(
      '/api/admin/tickets/scan',
      body: json.encode({'qrCode': qrCode}),
    );

    final data = json.decode(response.body);

    print("Pauloooo>>>> $data");

    if (response.statusCode == 200) {
      _showSuccessMessage(data['message'] ?? 'Scan effectué avec succès');
    } else if (response.statusCode == 401) {
      await _logout();
    } else {
      var errorMessage = 'Une erreur s\'est produite';
      if (data != null && data['error'] is String) {
        errorMessage = data['error'];
      }
      _showErrorMessage(errorMessage);
    }
    try {} catch (e) {
      _showErrorMessage('Erreur de connexion réseau');
      rethrow;
    } finally {
      setState(() {
        _isLoading = false;
      });

      // Reprendre la caméra après 2 secondes
      Future.delayed(Duration(seconds: 2), () {
        controller.start();
      });
    }
  }

  void _showSuccessMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _showErrorMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.error, color: Colors.white),
            SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _logout() async {
    final shouldRedirect = await NextAuthService.getInstance().signOut();
    if (shouldRedirect) {
      Navigator.of(
        // ignore: use_build_context_synchronously
        context,
      ).pushReplacement(MaterialPageRoute(builder: (context) => LoginScreen()));
    }
  }

  void _toggleFlash() async {
    await controller.toggleTorch();
    setState(() {
      _isFlashOn = !_isFlashOn;
    });
  }

  @override
  dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Scanner QR Code'),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(_isFlashOn ? Icons.flash_on : Icons.flash_off),
            onPressed: _toggleFlash,
          ),
          IconButton(icon: Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(controller: controller, onDetect: _onDetect),
          // Simple overlay similar to previous one
          IgnorePointer(
            ignoring: true,
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.blue, width: 4),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black54,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.blue.shade700),
                        SizedBox(height: 16),
                        Text(
                          'Traitement en cours...',
                          style: TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 100,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Pointez la caméra vers un QR Code',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
