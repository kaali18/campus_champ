import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _adminPasscodeController = TextEditingController();
  bool _isLoading = false;
  bool _isAdminLogin = false;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1000),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _adminPasscodeController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      String endpoint = _isAdminLogin ? '/api/admin/login' : '/api/login';
      Map<String, dynamic> body = _isAdminLogin
          ? {'passcode': _adminPasscodeController.text}
          : {
              'email': _emailController.text,
              'password': _passwordController.text,
            };

      final response = await http.post(
        Uri.parse('https://campuschamp-backend.onrender.com$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        
        // For admin login, always use _isAdminLogin flag since server should confirm
        final bool isAdminFromServer = _isAdminLogin ? true : (data['isAdmin'] ?? false);
        
        print('DEBUG: Login successful - isAdmin: $isAdminFromServer, token: ${data['token']?.substring(0, 10)}...');
        
        await authProvider.setToken(data['token'], isAdminFromServer);
        
        // Also set in SharedPreferences for compatibility
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token']);
        await prefs.setBool('isAdmin', isAdminFromServer);
        
        print('DEBUG: Saved to preferences - token and isAdmin: $isAdminFromServer');
        
        if (isAdminFromServer) {
          print('DEBUG: Navigating to admin dashboard');
          Navigator.pushReplacementNamed(context, '/admin');
        } else {
          print('DEBUG: Navigating to user dashboard');
          Navigator.pushReplacementNamed(context, '/dashboard');
        }
      } else {
        _showErrorDialog(data['error'] ?? 'Login failed');
      }
    } catch (e) {
      _showErrorDialog('Network error. Please check your connection.');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1E2A3A),
        title: Text('Error', style: TextStyle(color: Colors.white)),
        content: Text(message, style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK', style: TextStyle(color: Colors.blue[400])),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 800;
    final cardWidth = isDesktop ? 500.0 : screenWidth * 0.9;
    
    return Scaffold(
      backgroundColor: Color(0xFF121926),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 40 : 24, 
                vertical: isDesktop ? 60 : 40
              ),
              child: Container(
                width: cardWidth,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: isDesktop ? 40 : 20),
                      Center(
                        child: Text(
                          'Campus Champ',
                          style: TextStyle(
                            fontSize: isDesktop ? 48 : 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      SizedBox(height: isDesktop ? 20 : 10),
                      Center(
                        child: Text(
                          'Login to your account',
                          style: TextStyle(
                            fontSize: isDesktop ? 20 : 16,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      SizedBox(height: isDesktop ? 60 : 40),
                      Card(
                        elevation: 8,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        color: Color(0xFF1E2A3A),
                        child: Padding(
                          padding: EdgeInsets.all(isDesktop ? 32 : 24),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: () => setState(() => _isAdminLogin = false),
                                      child: Text(
                                        'User Login',
                                        style: TextStyle(fontSize: isDesktop ? 18 : 16),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: !_isAdminLogin ? Colors.blue[600] : Colors.grey[700],
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.symmetric(vertical: isDesktop ? 16 : 14),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: () => setState(() => _isAdminLogin = true),
                                      child: Text(
                                        'Admin Login',
                                        style: TextStyle(fontSize: isDesktop ? 18 : 16),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _isAdminLogin ? Colors.blue[600] : Colors.grey[700],
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.symmetric(vertical: isDesktop ? 16 : 14),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: isDesktop ? 32 : 24),
                              if (!_isAdminLogin) ...[
                                TextFormField(
                                  controller: _emailController,
                                  decoration: InputDecoration(
                                    labelText: 'Email',
                                    labelStyle: TextStyle(color: Colors.white70),
                                    prefixIcon: Icon(Icons.email, color: Colors.blue[400]),
                                    filled: true,
                                    fillColor: Color(0xFF2A3647),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Color.fromARGB(255, 66, 165, 245), width: 2),
                                    ),
                                  ),
                                  style: TextStyle(color: Colors.white),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please enter your email';
                                    }
                                    if (!value.contains('@')) {
                                      return 'Please enter a valid email';
                                    }
                                    return null;
                                  },
                                ),
                                SizedBox(height: 16),
                                TextFormField(
                                  controller: _passwordController,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    labelStyle: TextStyle(color: Colors.white70),
                                    prefixIcon: Icon(Icons.lock, color: Colors.blue[400]),
                                    filled: true,
                                    fillColor: Color(0xFF2A3647),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Color.fromARGB(255, 66, 165, 245), width: 2),
                                    ),
                                  ),
                                  style: TextStyle(color: Colors.white),
                                  obscureText: true,
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please enter your password';
                                    }
                                    return null;
                                  },
                                ),
                              ] else ...[
                                TextFormField(
                                  controller: _adminPasscodeController,
                                  decoration: InputDecoration(
                                    labelText: 'Admin Passcode',
                                    labelStyle: TextStyle(color: Colors.white70),
                                    prefixIcon: Icon(Icons.admin_panel_settings, color: Colors.blue[400]),
                                    filled: true,
                                    fillColor: Color(0xFF2A3647),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Color.fromARGB(255, 66, 165, 245), width: 2),
                                    ),
                                  ),
                                  style: TextStyle(color: Colors.white),
                                  obscureText: true,
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please enter admin passcode';
                                    }
                                    return null;
                                  },
                                ),
                              ],
                              SizedBox(height: 24),
                              ElevatedButton(
                                onPressed: _isLoading ? null : _login,
                                child: _isLoading
                                    ? CircularProgressIndicator(color: Colors.white)
                                    : Text(
                                        'Login',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue[600],
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(vertical: 16, horizontal: 50),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                SizedBox(height: 24),
               
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}