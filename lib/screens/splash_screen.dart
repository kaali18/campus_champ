import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';

class SplashScreen extends StatefulWidget {
  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkAuthStatus();
  }

  _checkAuthStatus() async {
    try {
      print('DEBUG: SplashScreen - Checking auth status...');
      
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? token = prefs.getString('token');
      bool? isAdmin = prefs.getBool('isAdmin');
      
      print('DEBUG: SplashScreen - token exists: ${token != null}, isAdmin: $isAdmin');
      
      await Future.delayed(Duration(seconds: 2));
      
      if (token != null && token.isNotEmpty) {
        // Validate token format (basic JWT check)
        if (_isValidJWTFormat(token)) {
          print('DEBUG: SplashScreen - Valid token format detected');
          
          // Update the auth provider with the found credentials
          final authProvider = Provider.of<AuthProvider>(context, listen: false);
          await authProvider.setToken(token, isAdmin ?? false);
          
          if (isAdmin == true) {
            print('DEBUG: SplashScreen - Navigating to admin dashboard');
            Navigator.pushReplacementNamed(context, '/admin');
          } else {
            print('DEBUG: SplashScreen - Navigating to user dashboard');
            Navigator.pushReplacementNamed(context, '/dashboard');
          }
        } else {
          // Invalid token, clear and go to login
          print('DEBUG: SplashScreen - Invalid token format, clearing');
          await prefs.clear();
          Navigator.pushReplacementNamed(context, '/login');
        }
      } else {
        print('DEBUG: SplashScreen - No token found, going to login');
        Navigator.pushReplacementNamed(context, '/login');
      }
    } catch (e) {
      print('Error in splash screen: $e');
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  bool _isValidJWTFormat(String token) {
    final parts = token.split('.');
    return parts.length == 3;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue[900],
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.star,
              size: 100,
              color: Colors.white,
            ),
            SizedBox(height: 20),
            Text(
              'Campus Champ',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Level Up Your Career',
              style: TextStyle(
                fontSize: 18,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: 30),
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
