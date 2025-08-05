import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthProvider with ChangeNotifier {
  String? _token;
  bool _isAdmin = false;
  bool _isLoading = true;

  String? get token => _token;
  bool get isAdmin => _isAdmin;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null;

  // Constructor that automatically loads saved data
  AuthProvider() {
    _loadFromPreferences();
  }

  // Load token and admin status from SharedPreferences
  Future<void> _loadFromPreferences() async {
    try {
      _isLoading = true;
      notifyListeners();
      
      SharedPreferences prefs = await SharedPreferences.getInstance();
      _token = prefs.getString('token');
      _isAdmin = prefs.getBool('isAdmin') ?? false;
      
      // Debug logging
      print('DEBUG: AuthProvider loaded - token exists: ${_token != null}, isAdmin: $_isAdmin');
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      print('Error loading auth data from preferences: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // Set token and save to SharedPreferences
  Future<void> setToken(String token, bool isAdmin) async {
    try {
      _token = token;
      _isAdmin = isAdmin;
      
      // Save to SharedPreferences
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', token);
      await prefs.setBool('isAdmin', isAdmin);
      
      notifyListeners();
    } catch (e) {
      print('Error saving auth data: $e');
      // Still update in memory even if saving fails
      _token = token;
      _isAdmin = isAdmin;
      notifyListeners();
    }
  }

  // Clear token and remove from SharedPreferences
  Future<void> clearToken() async {
    try {
      _token = null;
      _isAdmin = false;
      
      // Remove from SharedPreferences
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      await prefs.remove('isAdmin');
      
      notifyListeners();
    } catch (e) {
      print('Error clearing auth data: $e');
      // Still clear in memory even if removing from storage fails
      _token = null;
      _isAdmin = false;
      notifyListeners();
    }
  }

  // Method to refresh/validate token if needed
  Future<bool> validateToken() async {
    if (_token == null) return false;
    
    // You can add actual token validation logic here
    // For now, just return true if token exists
    return true;
  }

  // Method to manually reload from preferences (useful for debugging)
  Future<void> reloadFromPreferences() async {
    await _loadFromPreferences();
  }
}