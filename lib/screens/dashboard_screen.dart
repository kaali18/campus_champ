import 'dart:convert';
import 'package:campus_champ/screens/missions_screen.dart';
import 'package:campus_champ/screens/qr_generation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class DashboardScreen extends StatefulWidget {
  @override
  _DashboardScreenState createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  final String _baseUrl = 'https://campuschamp-backend.onrender.com';
  Map<String, dynamic>? _userProfile;
  List<dynamic> _missions = [];
  List<dynamic> _leaderboard = [];
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  String? _errorMessage;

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
    _loadUserData();
    _loadMissions();
    _loadLeaderboard();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<String?> _getToken() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }

  Future<void> _loadUserData() async {
    String? token = await _getToken();
    if (token == null) {
      setState(() => _errorMessage = 'No authentication token found.');
      return;
    }

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/profile'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        setState(() {
          _userProfile = jsonDecode(response.body);
          _errorMessage = null;
        });
      } else {
        setState(() => _errorMessage = 'Failed to load profile: ${response.body}');
      }
    } catch (e) {
      setState(() => _errorMessage = 'Error loading user data: $e');
    }
  }

  Future<void> _loadMissions() async {
    String? token = await _getToken();
    if (token == null) return;

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/missions'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        setState(() {
          _missions = jsonDecode(response.body) ?? [];
        });
      } else {
        setState(() => _errorMessage = 'Failed to load missions: ${response.body}');
      }
    } catch (e) {
      setState(() => _errorMessage = 'Error loading missions: $e');
    }
  }

  Future<void> _loadLeaderboard() async {
    String? token = await _getToken();
    if (token == null) return;

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/leaderboard'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _leaderboard = (data is List)
              ? data
              : data['leaderboard'] is List
                  ? data['leaderboard']
                  : [];
        });
      } else {
        setState(() => _errorMessage = 'Failed to load leaderboard: ${response.body}');
      }
    } catch (e) {
      setState(() => _errorMessage = 'Error loading leaderboard: $e');
    }
  }

  Future<void> _logout() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 1024;

    return Scaffold(
      backgroundColor: Color(0xFF121926),
      appBar: isDesktop ? null : AppBar(
        title: Text(
          'Campus Champ',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Color(0xFF1E2A3A),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.logout, color: Colors.white),
            onPressed: _logout,
          ),
        ],
      ),
      body: isDesktop
          ? _buildDesktopLayout()
          : FadeTransition(
              opacity: _fadeAnimation,
              child: _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _errorMessage!,
                            style: TextStyle(color: Colors.red[400], fontSize: 16),
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() => _errorMessage = null);
                              _loadUserData();
                              _loadMissions();
                              _loadLeaderboard();
                            },
                            child: Text('Retry', style: TextStyle(fontSize: 16, color: Colors.white)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue[400],
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            ),
                          ),
                        ],
                      ),
                    )
                  : IndexedStack(
                      index: _currentIndex,
                      children: [
                        _buildDashboardTab(),
                        _buildMissionsTab(),
                        _buildLeaderboardTab(),
                        _buildProfileTab(),
                      ],
                    ),
            ),
      bottomNavigationBar: isDesktop ? null : BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: Color(0xFF1E2A3A),
        selectedItemColor: Colors.blue[400],
        unselectedItemColor: Colors.white70,
        selectedLabelStyle: TextStyle(fontWeight: FontWeight.bold),
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment),
            label: 'Missions',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.leaderboard),
            label: 'Leaderboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardTab() {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth > 600;
    
    return SingleChildScrollView(
      padding: EdgeInsets.all(isTablet ? 32 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_userProfile != null) ...[
            Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              color: Color(0xFF1E2A3A),
              child: Padding(
                padding: EdgeInsets.all(isTablet ? 24 : 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: isTablet ? 35 : 30,
                          backgroundColor: Colors.blue[400],
                          child: Icon(Icons.person, size: isTablet ? 45 : 40, color: Colors.white),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _userProfile!['name'] ?? 'Unknown User',
                                style: TextStyle(
                                  fontSize: isTablet ? 24 : 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                _userProfile!['college'] ?? 'No College',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: isTablet ? 16 : 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStatCard('Level', '${_userProfile!['level'] ?? 0}', Icons.star),
                        _buildStatCard('XP', '${_userProfile!['totalXP'] ?? 0}', Icons.bolt),
                        _buildStatCard(
                          'QR Scans',
                          '${(_userProfile!['qrCodes'] as List<dynamic>?)?.fold<int>(0, (sum, qr) => sum + (qr['scansCount'] as int? ?? 0)) ?? 0}',
                          Icons.qr_code,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: isTablet ? 32 : 24),
          ],
          Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: isTablet ? 22 : 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: isTablet ? 16 : 12),
          isTablet
              ? Row(
                  children: [
                    Expanded(
                      child: Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => QRGeneratorScreen()),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(Icons.qr_code, size: 60, color: Colors.blue[400]),
                                SizedBox(height: 12),
                                Text(
                                  'Generate QR',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: InkWell(
                          onTap: () => setState(() => _currentIndex = 1),
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(Icons.assignment, size: 60, color: Colors.blue[400]),
                                SizedBox(height: 12),
                                Text(
                                  'View Missions',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => QRGeneratorScreen()),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(isTablet ? 20 : 16),
                            child: Column(
                              children: [
                                Icon(Icons.qr_code, size: isTablet ? 50 : 40, color: Colors.blue[400]),
                                SizedBox(height: isTablet ? 12 : 8),
                                Text(
                                  'Generate QR',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                    fontSize: isTablet ? 16 : 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: isTablet ? 16 : 12),
                    Expanded(
                      child: Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: InkWell(
                          onTap: () => setState(() => _currentIndex = 1),
                          child: Padding(
                            padding: EdgeInsets.all(isTablet ? 20 : 16),
                            child: Column(
                              children: [
                                Icon(Icons.assignment, size: isTablet ? 50 : 40, color: Colors.blue[400]),
                                SizedBox(height: isTablet ? 12 : 8),
                                Text(
                                  'View Missions',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                    fontSize: isTablet ? 16 : 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
          SizedBox(height: 24),
          Text(
            'Mission Progress',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 12),
          if (_missions.isNotEmpty) ...[
            Card(
              color: Color(0xFF1E2A3A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: _missions.isNotEmpty
                          ? (_missions.where((m) => m['completed'] == 'approved').length / _missions.length)
                          : 0.0,
                      backgroundColor: Colors.grey[700],
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.blue[400]!),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '${_missions.where((m) => m['completed'] == 'approved').length} of ${_missions.length} missions completed',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, size: 30, color: Colors.blue[400]),
        SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.white70),
        ),
      ],
    );
  }

  Widget _buildMissionsTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Missions',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 16),
          if (_missions.isEmpty)
            Center(child: CircularProgressIndicator(color: Colors.blue[400]))
          else
            ...(_missions.map((mission) => _buildMissionCard(mission)).toList()),
        ],
      ),
    );
  }

  Widget _buildMissionCard(Map<String, dynamic> mission) {
    Color statusColor;
    String statusText;
    IconData statusIcon;

    switch (mission['completed'] as String? ?? 'not_started') {
      case 'approved':
        statusColor = Colors.green;
        statusText = 'Completed';
        statusIcon = Icons.check_circle;
        break;
      case 'pending':
        statusColor = Colors.orange;
        statusText = 'Pending Review';
        statusIcon = Icons.pending;
        break;
      case 'rejected':
        statusColor = Colors.red;
        statusText = 'Rejected';
        statusIcon = Icons.cancel;
        break;
      default:
        statusColor = Colors.grey;
        statusText = 'Not Started';
        statusIcon = Icons.radio_button_unchecked;
    }

    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Color(0xFF1E2A3A),
      child: InkWell(
        onTap: (mission['completed'] as String? ?? 'not_started') == 'not_started' ||
                (mission['completed'] as String? ?? 'not_started') == 'rejected'
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MissionDetailScreen(mission: mission),
                  ),
                )
            : null,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mission['title'] ?? 'Untitled Mission',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          mission['description'] ?? 'No description',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Icon(statusIcon, color: statusColor),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'XP: ${mission['xp'] ?? 0}',
                    style: TextStyle(
                      color: Colors.blue[400],
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if ((mission['completed'] as String? ?? 'not_started') == 'approved')
                    Text(
                      'Earned: ${mission['xpEarned'] ?? 0} XP',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeaderboardTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Leaderboard',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 16),
          if (_leaderboard.isEmpty)
            Center(child: CircularProgressIndicator(color: Colors.blue[400]))
          else
            ...(_leaderboard.asMap().entries.map((entry) {
              int index = entry.key;
              Map<String, dynamic> user = entry.value;
              return _buildLeaderboardCard(user, index);
            }).toList()),
        ],
      ),
    );
  }

  Widget _buildLeaderboardCard(Map<String, dynamic> user, int index) {
    Color rankColor;
    IconData rankIcon;

    switch (index) {
      case 0:
        rankColor = Colors.amber;
        rankIcon = Icons.emoji_events;
        break;
      case 1:
        rankColor = Colors.grey;
        rankIcon = Icons.emoji_events;
        break;
      case 2:
        rankColor = Colors.brown;
        rankIcon = Icons.emoji_events;
        break;
      default:
        rankColor = Colors.blue[400]!;
        rankIcon = Icons.person;
    }

    return Card(
      margin: EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Color(0xFF1E2A3A),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: rankColor,
              child: Icon(rankIcon, color: Colors.white),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user['name'] ?? 'Unknown User',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    user['college'] ?? 'No College',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${user['totalXP'] ?? 0} XP',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue[400],
                  ),
                ),
                Text(
                  '${user['totalScans'] ?? 0} scans',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_userProfile != null) ...[
            Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              color: Color(0xFF1E2A3A),
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: Colors.blue[400],
                      child: Icon(Icons.person, size: 60, color: Colors.white),
                    ),
                    SizedBox(height: 16),
                    Text(
                      _userProfile!['name'] ?? 'Unknown User',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      _userProfile!['email'] ?? 'No Email',
                      style: TextStyle(color: Colors.white70),
                    ),
                    SizedBox(height: 16),
                    Divider(color: Colors.white30),
                    _buildProfileInfo('College', _userProfile!['college'] ?? 'No College'),
                    _buildProfileInfo('Phone', _userProfile!['phoneNumber'] ?? 'No Phone'),
                    _buildProfileInfo('Level', '${_userProfile!['level'] ?? 0}'),
                    _buildProfileInfo('Total XP', '${_userProfile!['totalXP'] ?? 0}'),
                    _buildProfileInfo('QR Codes Generated', '${(_userProfile!['qrCodes'] as List<dynamic>?)?.length ?? 0}'),
                    _buildProfileInfo(
                      'Total Scans',
                      '${(_userProfile!['qrCodes'] as List<dynamic>?)?.fold<int>(0, (sum, qr) => sum + (qr['scansCount'] as int? ?? 0)) ?? 0}',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileInfo(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          Text(
            value,
            style: TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: _errorMessage != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red[400], fontSize: 18),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () {
                      setState(() => _errorMessage = null);
                      _loadUserData();
                      _loadMissions();
                      _loadLeaderboard();
                    },
                    child: Text('Retry', style: TextStyle(fontSize: 16, color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue[400],
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    ),
                  ),
                ],
              ),
            )
          : Row(
              children: [
                // Sidebar Navigation
                Container(
                  width: 280,
                  color: Color(0xFF1E2A3A),
                  child: Column(
                    children: [
                      // Header
                      Container(
                        padding: EdgeInsets.all(24),
                        child: Row(
                          children: [
                            Icon(Icons.school, color: Colors.blue[400], size: 32),
                            SizedBox(width: 12),
                            Text(
                              'Campus Champ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(color: Colors.white24),
                      // Navigation Items
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          children: [
                            _buildNavItem(Icons.dashboard, 'Dashboard', 0),
                            _buildNavItem(Icons.assignment, 'Missions', 1),
                            _buildNavItem(Icons.leaderboard, 'Leaderboard', 2),
                            _buildNavItem(Icons.person, 'Profile', 3),
                          ],
                        ),
                      ),
                      // Logout Button
                      Padding(
                        padding: EdgeInsets.all(16),
                        child: ElevatedButton.icon(
                          onPressed: _logout,
                          icon: Icon(Icons.logout, color: Colors.white),
                          label: Text('Logout', style: TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red[600],
                            minimumSize: Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Main Content Area
                Expanded(
                  child: Container(
                    child: [
                      _buildDesktopDashboardTab(),
                      _buildDesktopMissionsTab(),
                      _buildDesktopLeaderboardTab(),
                      _buildDesktopProfileTab(),
                    ][_currentIndex],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildNavItem(IconData icon, String title, int index) {
    final isSelected = _currentIndex == index;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        leading: Icon(
          icon,
          color: isSelected ? Colors.blue[400] : Colors.white70,
          size: 24,
        ),
        title: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.blue[400] : Colors.white70,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 16,
          ),
        ),
        selected: isSelected,
        selectedTileColor: Colors.blue.withOpacity(0.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        onTap: () => setState(() => _currentIndex = index),
      ),
    );
  }

  Widget _buildDesktopDashboardTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dashboard',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 24),
          if (_userProfile != null) ...[
            Row(
              children: [
                // Profile Card
                Expanded(
                  flex: 2,
                  child: Card(
                    elevation: 8,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    color: Color(0xFF1E2A3A),
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 40,
                                backgroundColor: Colors.blue[400],
                                child: Icon(Icons.person, size: 50, color: Colors.white),
                              ),
                              SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _userProfile!['name'] ?? 'Unknown User',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      _userProfile!['college'] ?? 'No College',
                                      style: TextStyle(color: Colors.white70, fontSize: 16),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildDesktopStatCard('Level', '${_userProfile!['level'] ?? 0}', Icons.star),
                              _buildDesktopStatCard('XP', '${_userProfile!['totalXP'] ?? 0}', Icons.bolt),
                              _buildDesktopStatCard(
                                'QR Scans',
                                '${(_userProfile!['qrCodes'] as List<dynamic>?)?.fold<int>(0, (sum, qr) => sum + (qr['scansCount'] as int? ?? 0)) ?? 0}',
                                Icons.qr_code,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 20),
                // Quick Actions
                Expanded(
                  flex: 1,
                  child: Column(
                    children: [
                      Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => QRGeneratorScreen()),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(Icons.qr_code, size: 60, color: Colors.blue[400]),
                                SizedBox(height: 16),
                                Text(
                                  'Generate QR',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      Card(
                        color: Color(0xFF1E2A3A),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: InkWell(
                          onTap: () => setState(() => _currentIndex = 1),
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(Icons.assignment, size: 60, color: Colors.blue[400]),
                                SizedBox(height: 16),
                                Text(
                                  'View Missions',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 32),
          ],
          // Mission Progress Section
          Text(
            'Mission Progress',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 16),
          if (_missions.isNotEmpty) ...[
            GridView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 1.5,
              ),
              itemCount: _missions.length > 6 ? 6 : _missions.length,
              itemBuilder: (context, index) {
                final mission = _missions[index];
                return Card(
                  color: Color(0xFF1E2A3A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mission['title'] ?? 'Unknown Mission',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 8),
                        Text(
                          '${mission['xpReward'] ?? 0} XP',
                          style: TextStyle(color: Colors.blue[400], fontSize: 14),
                        ),
                        Spacer(),
                        LinearProgressIndicator(
                          value: 0.5, // You can calculate actual progress
                          backgroundColor: Colors.grey[700],
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.blue[400]!),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ] else ...[
            Card(
              color: Color(0xFF1E2A3A),
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No missions available',
                    style: TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopMissionsTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Missions',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 24),
          _buildMissionsTab(), // Reuse the existing missions tab content
        ],
      ),
    );
  }

  Widget _buildDesktopLeaderboardTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Leaderboard',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 24),
          _buildLeaderboardTab(), // Reuse the existing leaderboard tab content
        ],
      ),
    );
  }

  Widget _buildDesktopProfileTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Profile',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 24),
          _buildProfileTab(), // Reuse the existing profile tab content
        ],
      ),
    );
  }

  Widget _buildDesktopStatCard(String label, String value, IconData icon) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF2A3647),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.blue[400], size: 32),
          SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}