import 'package:eticket/screens/login_screen.dart';
import 'package:eticket/screens/scanner_screen.dart';
import 'package:flutter/material.dart';
import 'auth.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'E-Ticket',
      debugShowCheckedModeBanner: false,
      home: AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool? _isLoggedIn;

  @override
  void initState() {
    super.initState();
    _checkAuthStatus();
  }

  Future<void> _checkAuthStatus() async {
    final authService = NextAuthService.getInstance();
    try {
      final session = await authService.getCurrentSession();
      setState(() {
        _isLoggedIn = session != null;
      });
    } catch (e) {
      setState(() {
        _isLoggedIn = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoggedIn == null) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return _isLoggedIn! ? ScannerScreen() : LoginScreen();
  }
}
