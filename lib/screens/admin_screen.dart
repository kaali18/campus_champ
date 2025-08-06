import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart' show CsvToListConverter;
import 'dart:io';

import '../providers/auth_provider.dart';

class AdminDashboard extends StatefulWidget {
  @override
  _AdminDashboardState createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> with SingleTickerProviderStateMixin {
  final String _baseUrl = 'https://campuschamp-backend.onrender.com';
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _filteredUsers = [];
  bool _isLoading = true;
  bool _isUploadingCSV = false;
  bool _isRedirecting = false;
  String? _errorMessage;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
  // Search controller
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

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
    
    // Add search listener
    _searchController.addListener(_onSearchChanged);
    
    // Initialize and load data with delay to ensure context is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(Duration(milliseconds: 100), () {
        if (mounted) {
          _initializeAndLoadData();
        }
      });
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;
    if (_searchController.text.isEmpty) {
      setState(() {
        _filteredUsers = List.from(_users);
        _isSearching = false;
      });
    } else {
      setState(() {
        _isSearching = true;
        _filteredUsers = _users.where((user) {
          final email = user['email']?.toString().toLowerCase() ?? '';
          final name = user['name']?.toString().toLowerCase() ?? '';
          final searchTerm = _searchController.text.toLowerCase();
          return email.contains(searchTerm) || name.contains(searchTerm);
        }).toList();
      });
    }
  }

  Future<void> _initializeAndLoadData() async {
    if (!mounted) return;

    try {
      print('DEBUG: Initializing admin dashboard...');
      
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      
      // Wait for auth provider to finish loading if it's still loading
      int waitAttempts = 0;
      while (authProvider.isLoading && waitAttempts < 10) {
        print('DEBUG: Waiting for auth provider to load... (attempt ${waitAttempts + 1})');
        await Future.delayed(Duration(milliseconds: 200));
        waitAttempts++;
      }
      
      // Force reload from preferences if still not loaded
      if (authProvider.isLoading || (!authProvider.isAuthenticated && !authProvider.isAdmin)) {
        print('DEBUG: Force reloading auth from preferences...');
        await authProvider.reloadFromPreferences();
      }
      
      // Fallback: Check SharedPreferences directly
      if (!authProvider.isAuthenticated || !authProvider.isAdmin) {
        print('DEBUG: Fallback: Checking SharedPreferences directly...');
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('token');
        final isAdmin = prefs.getBool('isAdmin') ?? false;
        
        print('DEBUG: Fallback check - token exists: ${token != null}, isAdmin: $isAdmin');
        
        if (token != null && token.isNotEmpty && isAdmin) {
          print('DEBUG: Found valid admin token in SharedPreferences, updating provider...');
          await authProvider.setToken(token, isAdmin);
        }
      }
      
      print('DEBUG: Final auth state - isAuthenticated: ${authProvider.isAuthenticated}, isAdmin: ${authProvider.isAdmin}');
      print('DEBUG: Token exists: ${authProvider.token != null}');
      
      if (!authProvider.isAuthenticated || authProvider.token == null || authProvider.token!.isEmpty) {
        print('DEBUG: Authentication failed - redirecting to login');
        _redirectToLogin();
        return;
      }
      
      if (!_isValidJWTFormat(authProvider.token!)) {
        print('DEBUG: Invalid token format - clearing and redirecting');
        await authProvider.clearToken();
        _redirectToLogin();
        return;
      }
      
      if (!authProvider.isAdmin) {
        print('DEBUG: User is not admin - access denied');
        setState(() {
          _errorMessage = 'Access denied. Admin privileges required.';
          _isLoading = false;
        });
        
        // Delay redirect to show error message
        Future.delayed(Duration(seconds: 2), () {
          if (mounted) _redirectToLogin();
        });
        return;
      }
      
      print('DEBUG: Starting data load...');
      await _loadData();
    } catch (e) {
      print('DEBUG: Error in initialization: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Error initializing dashboard: $e';
          _isLoading = false;
        });
      }
    }
  }

  bool _isValidJWTFormat(String token) {
    final parts = token.split('.');
    return parts.length == 3;
  }

  void _redirectToLogin() {
    if (mounted && !_isRedirecting) {
      print('DEBUG: Redirecting to login...');
      _isRedirecting = true;
      
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      
      if (!authProvider.isAuthenticated || authProvider.token == null) {
        print('DEBUG: Auth lost during data load - redirecting');
        _redirectToLogin();
        return;
      }

      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      print('DEBUG: Making API calls...');
      
      final results = await Future.wait([
        _fetchSubmissions(authProvider.token!),
        _fetchUsers(authProvider.token!),
      ]);

      if (mounted) {
        print('DEBUG: Data loaded successfully');
        setState(() {
          _tasks = results[0];
          _users = results[1];
          _filteredUsers = List.from(_users);
          _isLoading = false;
        });
      }
    } catch (e) {
      print('DEBUG: Error in _loadData: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Error loading admin data: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchSubmissions(String token) async {
    try {
      print('DEBUG: Fetching submissions...');
      
      final response = await http.get(
        Uri.parse('$_baseUrl/api/admin/submissions'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(Duration(seconds: 15));

      print('DEBUG: Submissions response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        print('DEBUG: Submissions loaded: ${data['submissions']?.length ?? 0}');
        return List<Map<String, dynamic>>.from(data['submissions'] ?? []);
      } else if (response.statusCode == 401) {
        print('DEBUG: 401 error in fetchSubmissions - token expired');
        if (mounted) {
          _showError('Session expired. Please log in again.');
          await Provider.of<AuthProvider>(context, listen: false).clearToken();
          _redirectToLogin();
        }
        return [];
      } else {
        print('DEBUG: API error ${response.statusCode}: ${response.body}');
        throw Exception('Failed to load submissions: ${response.statusCode}');
      }
    } catch (e) {
      print('DEBUG: Exception in fetchSubmissions: $e');
      if (mounted) {
        _showError('Failed to fetch submissions: $e');
      }
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _fetchUsers(String token) async {
    try {
      print('DEBUG: Fetching users...');
      
      final response = await http.get(
        Uri.parse('$_baseUrl/api/admin/users'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(Duration(seconds: 15));

      print('DEBUG: Users response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        print('DEBUG: Users loaded: ${data['users']?.length ?? 0}');
        return List<Map<String, dynamic>>.from(data['users'] ?? []);
      } else if (response.statusCode == 401) {
        print('DEBUG: 401 error in fetchUsers - token expired');
        if (mounted) {
          _showError('Session expired. Please log in again.');
          await Provider.of<AuthProvider>(context, listen: false).clearToken();
          _redirectToLogin();
        }
        return [];
      } else {
        print('DEBUG: API error ${response.statusCode}: ${response.body}');
        throw Exception('Failed to load users: ${response.statusCode}');
      }
    } catch (e) {
      print('DEBUG: Exception in fetchUsers: $e');
      if (mounted) {
        _showError('Failed to fetch users: $e');
      }
      return [];
    }
  }

  Future<void> _uploadCSV() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _isUploadingCSV = true;
        });

        File file = File(result.files.single.path!);
        
        // Validate CSV headers
        String csvString = await file.readAsString();
        List<List<dynamic>> csvTable = CsvToListConverter().convert(csvString);
        
        if (csvTable.isEmpty) {
          _showError('CSV file is empty');
          setState(() {
            _isUploadingCSV = false;
          });
          return;
        }

        List<String> headers = csvTable[0].map((e) => e.toString().toLowerCase().trim()).toList();
        List<String> expectedHeaders = ['name', 'email', 'district', 'password'];
        
        for (String header in expectedHeaders) {
          if (!headers.contains(header)) {
            _showError('Missing required column: $header');
            setState(() {
              _isUploadingCSV = false;
            });
            return;
          }
        }

        await _uploadCSVFile(file);
      } else {
        _showError('No file selected');
        setState(() {
          _isUploadingCSV = false;
        });
      }
    } catch (e) {
      _showError('Error processing CSV: $e');
      setState(() {
        _isUploadingCSV = false;
      });
    }
  }

  Future<void> _uploadCSVFile(File file) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      if (!authProvider.isAuthenticated || authProvider.token == null) {
        _redirectToLogin();
        return;
      }

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl/api/admin/upload-students'),
      );

      request.headers['Authorization'] = 'Bearer ${authProvider.token}';
      request.files.add(await http.MultipartFile.fromPath('csvFile', file.path));

      final response = await request.send().timeout(Duration(seconds: 30));
      final responseBody = await response.stream.bytesToString();
      final data = jsonDecode(responseBody);

      if (response.statusCode == 200) {
        int successful = data['totalSuccessful'] ?? 0;
        int errors = data['totalErrors'] ?? 0;
        List<String> errorMessages = List<String>.from(data['errors'] ?? []);

        String message = 'CSV Upload completed: $successful users created, $errors failed';
        if (errors > 0) {
          message += '\nErrors:\n' + errorMessages.join('\n');
        }

        _showSuccessMessage(message);
        await _loadData();
      } else if (response.statusCode == 401) {
        if (mounted) {
          _showError('Session expired. Please log in again.');
          await authProvider.clearToken();
          _redirectToLogin();
        }
      } else {
        _showError('Failed to upload CSV: ${data['error'] ?? 'Unknown error'}');
      }
    } catch (e) {
      _showError('Error uploading CSV: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingCSV = false;
        });
      }
    }
  }

  Future<void> _approveTask(String taskId, bool approve) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      if (!authProvider.isAuthenticated) {
        _redirectToLogin();
        return;
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api/admin/submissions/$taskId/review'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${authProvider.token}',
        },
        body: jsonEncode({
          'status': approve ? 'approved' : 'rejected',
          'xpAwarded': approve ? 50 : 0,
        }),
      ).timeout(Duration(seconds: 15));

      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            final taskIndex = _tasks.indexWhere((t) => t['_id'] == taskId);
            if (taskIndex != -1) {
              _tasks[taskIndex]['status'] = approve ? 'approved' : 'rejected';
            }
          });
          _showSuccessMessage('${approve ? 'Approved' : 'Rejected'} task successfully');
        }
      } else if (response.statusCode == 401) {
        if (mounted) {
          _showError('Session expired. Please log in again.');
          await Provider.of<AuthProvider>(context, listen: false).clearToken();
          _redirectToLogin();
        }
      } else {
        _showError('Failed to update task: ${response.statusCode}');
      }
    } catch (e) {
      _showError('Error approving task: $e');
    }
  }

  Future<void> _deleteUser(String userId) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      if (!authProvider.isAuthenticated) {
        _redirectToLogin();
        return;
      }

      final confirmed = await _showConfirmationDialog('Delete User', 'Are you sure you want to delete this user?');
      if (!confirmed) return;

      final response = await http.delete(
        Uri.parse('$_baseUrl/api/admin/users/$userId'),
        headers: {'Authorization': 'Bearer ${authProvider.token}'},
      ).timeout(Duration(seconds: 15));

      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            _users.removeWhere((u) => u['_id'] == userId);
            _filteredUsers.removeWhere((u) => u['_id'] == userId);
          });
          _showSuccessMessage('User deleted successfully');
        }
      } else if (response.statusCode == 401) {
        if (mounted) {
          _showError('Session expired. Please log in again.');
          await Provider.of<AuthProvider>(context, listen: false).clearToken();
          _redirectToLogin();
        }
      } else {
        _showError('Failed to delete user: ${response.statusCode}');
      }
    } catch (e) {
      _showError('Error deleting user: $e');
    }
  }

  Future<bool> _showConfirmationDialog(String title, String content) async {
    if (!mounted) return false;
    return await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1E2A3A),
          title: Text(title, style: GoogleFonts.poppins(color: Colors.white)),
          content: Text(content, style: GoogleFonts.poppins(color: Colors.white70)),
          actions: [
            TextButton(
              child: Text('Cancel', style: GoogleFonts.poppins(color: Colors.white70)),
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TextButton(
              child: Text('Confirm', style: GoogleFonts.poppins(color: Colors.red[400])),
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        );
      },
    ) ?? false;
  }

  Future<void> _clearSharedPreferences() async {
    final confirmed = await _showConfirmationDialog(
      'Logout', 
      'Are you sure you want to logout?'
    );
    if (!confirmed) return;

    try {
      await Provider.of<AuthProvider>(context, listen: false).clearToken();
      _redirectToLogin();
    } catch (e) {
      print('Error clearing authentication state: $e');
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      _redirectToLogin();
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    print('DEBUG: Showing error: $message');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: Colors.red[400],
        duration: Duration(seconds: 4),
      ),
    );
  }

  void _showSuccessMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: Colors.green[600],
        duration: Duration(seconds: 6), // Increased duration for detailed messages
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 1024;
    final isTablet = screenWidth > 768;

    return Scaffold(
      backgroundColor: Color(0xFF121926),
      appBar: isDesktop ? null : AppBar(
        title: Text(
          'Admin Dashboard',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: Color(0xFF1E2A3A),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.upload_file, color: Colors.green[400]),
            onPressed: _isUploadingCSV ? null : _uploadCSV,
            tooltip: 'Upload CSV',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
            tooltip: 'Refresh Data',
          ),
          IconButton(
            icon: Icon(Icons.logout, color: Colors.orange[400]),
            onPressed: _clearSharedPreferences,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: isDesktop 
          ? _buildDesktopAdminLayout()
          : FadeTransition(
              opacity: _fadeAnimation,
              child: _isLoading
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.blue[400]),
                          SizedBox(height: 16),
                          Text(
                            'Loading dashboard...',
                            style: GoogleFonts.poppins(color: Colors.white70),
                          ),
                        ],
                      ),
                    )
                  : _errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: EdgeInsets.all(isTablet ? 32 : 24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.error_outline, color: Colors.red[400], size: isTablet ? 60 : 48),
                                SizedBox(height: isTablet ? 20 : 16),
                                Text(
                                  _errorMessage!,
                                  style: GoogleFonts.poppins(
                                    color: Colors.red[400], 
                                    fontSize: isTablet ? 18 : 16,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isTablet ? 32 : 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    ElevatedButton(
                                      onPressed: () {
                                        setState(() => _errorMessage = null);
                                        _initializeAndLoadData();
                                      },
                                      child: Text('Retry', style: GoogleFonts.poppins(color: Colors.white)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.blue[400],
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: isTablet ? 24 : 20, 
                                          vertical: isTablet ? 16 : 12,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: isTablet ? 16 : 12),
                                    ElevatedButton(
                                      onPressed: _redirectToLogin,
                                      child: Text('Login', style: GoogleFonts.poppins(color: Colors.white)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green[600],
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: isTablet ? 24 : 20, 
                                          vertical: isTablet ? 16 : 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          padding: EdgeInsets.all(isTablet ? 32 : 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_isUploadingCSV)
                                Container(
                                  width: double.infinity,
                                  padding: EdgeInsets.all(isTablet ? 20 : 16),
                                  margin: EdgeInsets.only(bottom: isTablet ? 32 : 24),
                                  decoration: BoxDecoration(
                                    color: Colors.orange[700],
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: isTablet ? 24 : 20,
                                        height: isTablet ? 24 : 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: isTablet ? 16 : 12),
                                      Text(
                                        'Uploading and processing CSV file...',
                                        style: GoogleFonts.poppins(
                                          color: Colors.white, 
                                          fontWeight: FontWeight.w500,
                                          fontSize: isTablet ? 16 : 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              Row(
                                children: [
                                  Expanded(
                                    child: _buildStatCard(
                                      'Total Submissions',
                                      _tasks.length.toString(),
                                Icons.assignment,
                                Colors.blue[400]!,
                              ),
                            ),
                            SizedBox(width: 16),
                            Expanded(
                              child: _buildStatCard(
                                'Total Users',
                                _users.length.toString(),
                                Icons.people,
                                Colors.green[400]!,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 32),
                        
                        Text(
                          'Pending Submissions',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 16),
                        
                        _tasks.isEmpty
                            ? _buildEmptyState('No pending submissions', Icons.assignment_turned_in)
                            : Column(
                                children: _tasks.map((task) => _buildTaskCard(task)).toList(),
                              ),
                        
                        SizedBox(height: 32),
                        
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Manage Users',
                              style: GoogleFonts.poppins(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _isUploadingCSV ? null : _uploadCSV,
                              icon: Icon(Icons.upload_file, size: 18),
                              label: Text('Upload CSV'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green[600],
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16),
                        
                        Container(
                          decoration: BoxDecoration(
                            color: Color(0xFF1E2A3A),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: TextField(
                            controller: _searchController,
                            style: GoogleFonts.poppins(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Search users by name or email...',
                              hintStyle: GoogleFonts.poppins(color: Colors.white60),
                              prefixIcon: Icon(Icons.search, color: Colors.white60),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.clear, color: Colors.white60),
                                      onPressed: () {
                                        _searchController.clear();
                                      },
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              filled: true,
                              fillColor: Colors.transparent,
                              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            ),
                          ),
                        ),
                        SizedBox(height: 16),
                        
                        _filteredUsers.isEmpty
                            ? _buildEmptyState(
                                _isSearching 
                                    ? 'No users found matching your search' 
                                    : 'No users found', 
                                Icons.people_outline
                              )
                            : Column(
                                children: _filteredUsers.map((user) => _buildUserCard(user)).toList(),
                              ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Color(0xFF1E2A3A),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 24),
              Spacer(),
              Text(
                value,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            title,
            style: GoogleFonts.poppins(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Color(0xFF1E2A3A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white38, size: 48),
          SizedBox(height: 16),
          Text(
            message,
            style: GoogleFonts.poppins(color: Colors.white70, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    return Container(
      margin: EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Color(0xFF1E2A3A),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    task['missionTitle'] ?? 'Untitled Mission',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(task['status']),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    task['status']?.toUpperCase() ?? 'UNKNOWN',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'User: ${task['userId']?['name'] ?? 'Unknown'}',
              style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14),
            ),
            if (task['submissionData']?['description'] != null) ...[
              SizedBox(height: 4),
              Text(
                task['submissionData']['description'],
                style: GoogleFonts.poppins(color: Colors.white60, fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (task['status'] == 'pending') ...[
              SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _approveTask(task['_id'], false),
                    icon: Icon(Icons.close, size: 18),
                    label: Text('Reject'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red[600],
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    ),
                  ),
                  SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => _approveTask(task['_id'], true),
                    icon: Icon(Icons.check, size: 18),
                    label: Text('Approve'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green[600],
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String? status) {
    switch (status?.toLowerCase()) {
      case 'pending':
        return Colors.orange[400]!;
      case 'approved':
        return Colors.green[400]!;
      case 'rejected':
        return Colors.red[400]!;
      default:
        return Colors.grey[400]!;
    }
  }

  Widget _buildUserCard(Map<String, dynamic> user) {
    return Container(
      margin: EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Color(0xFF1E2A3A),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: Colors.blue[400],
              child: Icon(Icons.person, color: Colors.white),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user['name'] ?? 'No Name',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    user['email'] ?? '',
                    style: GoogleFonts.poppins(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                  if (user['district'] != null) ...[
                    SizedBox(height: 2),
                    Text(
                      'District: ${user['district']}',
                      style: GoogleFonts.poppins(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.star, color: Colors.amber, size: 16),
                      SizedBox(width: 4),
                      Text(
                        '${user['totalXP'] ?? 0} XP',
                        style: GoogleFonts.poppins(
                          color: Colors.amber,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(width: 16),
                      Icon(Icons.trending_up, color: Colors.green[400], size: 16),
                      SizedBox(width: 4),
                      Text(
                        'Level ${user['level'] ?? 1}',
                        style: GoogleFonts.poppins(
                          color: Colors.green[400],
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              children: [
                Text(
                  'Joined',
                  style: GoogleFonts.poppins(
                    color: Colors.white60,
                    fontSize: 10,
                  ),
                ),
                Text(
                  user['createdAt'] != null 
                    ? DateTime.parse(user['createdAt']).day.toString().padLeft(2, '0') + '/' +
                      DateTime.parse(user['createdAt']).month.toString().padLeft(2, '0')
                    : 'N/A',
                  style: GoogleFonts.poppins(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                SizedBox(height: 8),
                IconButton(
                  icon: Icon(Icons.delete, color: Colors.red[400], size: 20),
                  onPressed: user['_id'] != null ? () => _deleteUser(user['_id']) : null,
                  tooltip: 'Delete User',
                  constraints: BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.all(4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteTask(String taskId) async {
    try {
      final confirmed = await _showConfirmationDialog('Delete Submission', 'Are you sure you want to delete this submission?');
      if (!confirmed) return;

      final response = await http.delete(
        Uri.parse('$_baseUrl/api/admin/tasks/$taskId'),
        headers: {
          'Authorization': 'Bearer ${Provider.of<AuthProvider>(context, listen: false).token}',
          'Content-Type': 'application/json',
        },
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        setState(() {
          _tasks.removeWhere((task) => task['_id'] == taskId);
        });
        _showSuccessMessage('Submission deleted successfully');
      } else {
        _showError('Failed to delete submission: ${response.statusCode}');
      }
    } catch (e) {
      _showError('Error deleting submission: $e');
    }
  }

  Widget _buildDesktopAdminLayout() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.blue[400]),
                  SizedBox(height: 20),
                  Text(
                    'Loading dashboard...',
                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 18),
                  ),
                ],
              ),
            )
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline, color: Colors.red[400], size: 80),
                        SizedBox(height: 24),
                        Text(
                          _errorMessage!,
                          style: GoogleFonts.poppins(color: Colors.red[400], fontSize: 20),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: 32),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () {
                                setState(() => _errorMessage = null);
                                _initializeAndLoadData();
                              },
                              icon: Icon(Icons.refresh, color: Colors.white),
                              label: Text('Retry', style: GoogleFonts.poppins(color: Colors.white, fontSize: 16)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue[400],
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                              ),
                            ),
                            SizedBox(width: 20),
                            ElevatedButton.icon(
                              onPressed: _redirectToLogin,
                              icon: Icon(Icons.login, color: Colors.white),
                              label: Text('Login', style: GoogleFonts.poppins(color: Colors.white, fontSize: 16)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green[600],
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : Row(
                  children: [
                    // Sidebar
                    Container(
                      width: 300,
                      color: Color(0xFF1E2A3A),
                      child: Column(
                        children: [
                          // Header
                          Container(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.admin_panel_settings, color: Colors.blue[400], size: 32),
                                    SizedBox(width: 12),
                                    Text(
                                      'Admin Panel',
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 20),
                                // Stats Overview
                                Column(
                                  children: [
                                    _buildDesktopSidebarStat('Total Submissions', _tasks.length.toString()),
                                    SizedBox(height: 12),
                                    _buildDesktopSidebarStat('Total Users', _users.length.toString()),
                                    SizedBox(height: 12),
                                    _buildDesktopSidebarStat('Pending Reviews', _tasks.where((task) => task['status'] == 'pending').length.toString()),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Divider(color: Colors.white24),
                          // Actions
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: _isUploadingCSV ? null : _uploadCSV,
                                    icon: Icon(Icons.upload_file, color: Colors.white),
                                    label: Text(
                                      'Upload CSV',
                                      style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green[600],
                                      minimumSize: Size(double.infinity, 50),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  ),
                                  SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: _loadData,
                                    icon: Icon(Icons.refresh, color: Colors.white),
                                    label: Text(
                                      'Refresh Data',
                                      style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.blue[600],
                                      minimumSize: Size(double.infinity, 50),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  ),
                                  Spacer(),
                                  ElevatedButton.icon(
                                    onPressed: _clearSharedPreferences,
                                    icon: Icon(Icons.logout, color: Colors.white),
                                    label: Text(
                                      'Logout',
                                      style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red[600],
                                      minimumSize: Size(double.infinity, 50),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Main Content
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header
                            Row(
                              children: [
                                Text(
                                  'Admin Dashboard',
                                  style: GoogleFonts.poppins(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Spacer(),
                                if (_isUploadingCSV) 
                                  Container(
                                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: Colors.orange[700],
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Processing CSV...',
                                          style: GoogleFonts.poppins(color: Colors.white, fontSize: 14),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            SizedBox(height: 32),
                            // Data Tables in Grid Layout
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Submissions Table
                                Expanded(
                                  flex: 2,
                                  child: Card(
                                    color: Color(0xFF1E2A3A),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Recent Submissions',
                                            style: GoogleFonts.poppins(
                                              fontSize: 24,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          SizedBox(height: 20),
                                          Container(
                                            height: 400,
                                            child: _tasks.isEmpty
                                                ? Center(
                                                    child: Text(
                                                      'No submissions found',
                                                      style: GoogleFonts.poppins(color: Colors.white70, fontSize: 16),
                                                    ),
                                                  )
                                                : ListView.builder(
                                                    itemCount: _tasks.length,
                                                    itemBuilder: (context, index) {
                                                      return _buildDesktopSubmissionCard(_tasks[index]);
                                                    },
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 20),
                                // Users Table
                                Expanded(
                                  flex: 1,
                                  child: Card(
                                    color: Color(0xFF1E2A3A),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                'Users',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 24,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Spacer(),
                                              Text(
                                                '${_filteredUsers.length}',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 18,
                                                  color: Colors.blue[400],
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: 16),
                                          // Search Bar
                                          Container(
                                            decoration: BoxDecoration(
                                              color: Color(0xFF2A3647),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: TextField(
                                              controller: _searchController,
                                              decoration: InputDecoration(
                                                hintText: 'Search users...',
                                                hintStyle: GoogleFonts.poppins(color: Colors.white54),
                                                prefixIcon: Icon(Icons.search, color: Colors.white54),
                                                border: InputBorder.none,
                                                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                              ),
                                              style: GoogleFonts.poppins(color: Colors.white),
                                            ),
                                          ),
                                          SizedBox(height: 16),
                                          Container(
                                            height: 320,
                                            child: _filteredUsers.isEmpty
                                                ? Center(
                                                    child: Text(
                                                      _isSearching ? 'No users found' : 'No users registered',
                                                      style: GoogleFonts.poppins(color: Colors.white70, fontSize: 16),
                                                    ),
                                                  )
                                                : ListView.builder(
                                                    itemCount: _filteredUsers.length,
                                                    itemBuilder: (context, index) {
                                                      return _buildDesktopUserCard(_filteredUsers[index]);
                                                    },
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildDesktopSidebarStat(String label, String value) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF2A3647),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.blue[400],
            ),
          ),
          SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.white70,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopSubmissionCard(Map<String, dynamic> task) {
    final status = task['status'] ?? 'unknown';
    final statusColor = status == 'approved' 
        ? Colors.green 
        : status == 'rejected' 
            ? Colors.red 
            : Colors.orange;

    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF2A3647),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: statusColor, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task['task'] ?? 'Unknown Task',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: GoogleFonts.poppins(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            'User: ${task['userEmail'] ?? 'Unknown'}',
            style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14),
          ),
          if (task['submittedAt'] != null) ...[
            SizedBox(height: 4),
            Text(
              'Submitted: ${DateTime.parse(task['submittedAt']).toLocal().toString().split('.')[0]}',
              style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12),
            ),
          ],
          SizedBox(height: 12),
          Row(
            children: [
              if (status == 'pending') ...[
                ElevatedButton(
                  onPressed: () => _approveTask(task['_id'], true),
                  child: Text('Approve', style: GoogleFonts.poppins(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green[600],
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _approveTask(task['_id'], false),
                  child: Text('Reject', style: GoogleFonts.poppins(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red[600],
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
              Spacer(),
              IconButton(
                onPressed: () => _deleteTask(task['_id']),
                icon: Icon(Icons.delete, color: Colors.red[400], size: 20),
                tooltip: 'Delete Submission',
                constraints: BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopUserCard(Map<String, dynamic> user) {
    return Container(
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color(0xFF2A3647),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            user['name'] ?? 'Unknown User',
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          SizedBox(height: 4),
          Text(
            user['email'] ?? 'No email',
            style: GoogleFonts.poppins(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
          SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Level ${user['level'] ?? 0} • ${user['totalXP'] ?? 0} XP',
                  style: GoogleFonts.poppins(
                    color: Colors.blue[400],
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.delete, color: Colors.red[400], size: 16),
                onPressed: user['_id'] != null ? () => _deleteUser(user['_id']) : null,
                tooltip: 'Delete User',
                constraints: BoxConstraints(minWidth: 24, minHeight: 24),
                padding: EdgeInsets.all(2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}