import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MissionDetailScreen extends StatefulWidget {
  final Map<String, dynamic> mission;

  MissionDetailScreen({required this.mission});

  @override
  _MissionDetailScreenState createState() => _MissionDetailScreenState();
}

class _MissionDetailScreenState extends State<MissionDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  List<File> _selectedImages = [];
  bool _isLoading = false;

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final pickedFiles = await picker.pickMultiImage();

    setState(() {
      _selectedImages = pickedFiles.map((file) => File(file.path)).toList();
    });
  }

  Future<void> _submitMission() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? token = prefs.getString('token');

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://campuschamp-backend.onrender.com/api/missions/${widget.mission['id']}/submit'),
      );

      request.headers['Authorization'] = 'Bearer $token';
      request.fields['description'] = _descriptionController.text;

      for (File image in _selectedImages) {
        request.files.add(await http.MultipartFile.fromPath('images', image.path));
      }

      var response = await request.send();
      var responseBody = await response.stream.bytesToString();
      var data = jsonDecode(responseBody);

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Mission submitted successfully!', style: TextStyle(fontFamily: 'Poppins'))),
        );
        Navigator.pop(context);
      } else {
        _showErrorDialog(data['error'] ?? 'Submission failed');
      }
    } catch (e) {
      _showErrorDialog('Error submitting mission: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Error', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
        content: Text(message, style: TextStyle(fontFamily: 'Poppins')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK', style: TextStyle(fontFamily: 'Poppins')),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Row(
      children: [
        // Mission Details Sidebar
        Container(
          width: 400,
          height: double.infinity,
          color: Color(0xFF1E2A3A),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.mission['title'] ?? 'Mission Title',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: 'Poppins',
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  widget.mission['description'] ?? 'Mission description',
                  style: TextStyle(
                    fontSize: 18, 
                    color: Colors.white70, 
                    fontFamily: 'Poppins',
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 24),
                Container(
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.blue[600],
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.blue[400]!),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.star, color: Colors.amber, size: 32),
                      SizedBox(width: 12),
                      Text(
                        '${widget.mission['xpReward'] ?? widget.mission['xp'] ?? 0} XP Reward',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 24),
                Text(
                  'Requirements:',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: 'Poppins',
                  ),
                ),
                SizedBox(height: 12),
                if (widget.mission['requirements'] != null)
                  ...widget.mission['requirements'].map<Widget>((req) => Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_circle, color: Colors.green, size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            req.toString(),
                            style: TextStyle(
                              fontSize: 16,
                              fontFamily: 'Poppins',
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )).toList(),
              ],
            ),
          ),
        ),
        // Submission Form Area
        Expanded(
          child: Container(
            color: Color(0xFF121926),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(40),
              child: Center(
                child: Container(
                  constraints: BoxConstraints(maxWidth: 600),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Submit Your Mission',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(height: 32),
                        Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(height: 12),
                        TextFormField(
                          controller: _descriptionController,
                          decoration: InputDecoration(
                            hintText: 'Describe what you did for this mission...',
                            hintStyle: TextStyle(fontFamily: 'Poppins', color: Colors.white54),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Colors.white24),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Colors.blue[400]!, width: 2),
                            ),
                            contentPadding: EdgeInsets.all(20),
                            filled: true,
                            fillColor: Color(0xFF1E2A3A),
                          ),
                          style: TextStyle(fontFamily: 'Poppins', fontSize: 16, color: Colors.white),
                          maxLines: 6,
                          validator: (value) => value?.isEmpty == true ? 'Please provide a description' : null,
                        ),
                        SizedBox(height: 32),
                        Text(
                          'Upload Images',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(height: 12),
                        GestureDetector(
                          onTap: _pickImages,
                          child: Container(
                            width: double.infinity,
                            height: 200,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white24, width: 2, style: BorderStyle.solid),
                              borderRadius: BorderRadius.circular(12),
                              color: Color(0xFF1E2A3A),
                            ),
                            child: _selectedImages.isEmpty
                                ? Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.cloud_upload, size: 64, color: Colors.white54),
                                      SizedBox(height: 16),
                                      Text(
                                        'Click to upload images',
                                        style: TextStyle(
                                          fontSize: 18,
                                          color: Colors.white70,
                                          fontFamily: 'Poppins',
                                        ),
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        'You can upload multiple images',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.white54,
                                          fontFamily: 'Poppins',
                                        ),
                                      ),
                                    ],
                                  )
                                : GridView.builder(
                                    padding: EdgeInsets.all(12),
                                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                    ),
                                    itemCount: _selectedImages.length,
                                    itemBuilder: (context, index) {
                                      return ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.file(
                                          _selectedImages[index],
                                          fit: BoxFit.cover,
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        SizedBox(height: 40),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submitMission,
                            child: _isLoading
                                ? CircularProgressIndicator(color: Colors.white)
                                : Text(
                                    'Submit Mission',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue[600],
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 1024;
    final isTablet = screenWidth > 600;

    return Scaffold(
      backgroundColor: Color(0xFF121926),
      appBar: AppBar(
        title: Text(
          widget.mission['title'] ?? 'Mission', 
          style: TextStyle(
            fontFamily: 'Poppins', 
            fontWeight: FontWeight.bold,
            fontSize: isTablet ? 22 : 18,
            color: Colors.white,
          ),
        ),
        backgroundColor: Color(0xFF1E2A3A),
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.white),
      ),
      body: isDesktop 
          ? _buildDesktopLayout() 
          : SingleChildScrollView(
              padding: EdgeInsets.all(isTablet ? 24 : 16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Card(
                      elevation: 4,
                      color: Color(0xFF1E2A3A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: EdgeInsets.all(isTablet ? 24 : 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.mission['title'] ?? 'Mission Title',
                              style: TextStyle(
                                fontSize: isTablet ? 28 : 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFamily: 'Poppins',
                              ),
                            ),
                            SizedBox(height: isTablet ? 12 : 8),
                            Text(
                              widget.mission['description'] ?? 'Mission description',
                              style: TextStyle(
                                fontSize: isTablet ? 18 : 16, 
                                color: Colors.white70, 
                                fontFamily: 'Poppins',
                              ),
                            ),
                            SizedBox(height: isTablet ? 20 : 16),
                            Row(
                              children: [
                                Icon(Icons.star, color: Colors.amber, size: isTablet ? 28 : 24),
                                SizedBox(width: isTablet ? 8 : 4),
                                Text(
                                  '${widget.mission['xpReward'] ?? widget.mission['xp'] ?? 0} XP',
                                  style: TextStyle(
                                    fontSize: isTablet ? 22 : 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue[400],
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isTablet ? 20 : 16),
                            Text(
                              'Requirements:',
                              style: TextStyle(
                                fontSize: isTablet ? 18 : 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFamily: 'Poppins',
                              ),
                            ),
                            SizedBox(height: 8),
                            if (widget.mission['requirements'] != null)
                              ...widget.mission['requirements'].map<Widget>((req) => Padding(
                                    padding: EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        Icon(Icons.check_circle_outline, size: 16, color: Colors.green),
                                        SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            req.toString(), 
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              color: Colors.white70,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )).toList(),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 16),
                    Card(
                      elevation: 4,
                      color: Color(0xFF1E2A3A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: EdgeInsets.all(isTablet ? 20 : 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Submit Your Work',
                              style: TextStyle(
                                fontSize: isTablet ? 24 : 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFamily: 'Poppins',
                              ),
                            ),
                            SizedBox(height: 16),
                            TextFormField(
                              controller: _descriptionController,
                              decoration: InputDecoration(
                                labelText: 'Description',
                                labelStyle: TextStyle(color: Colors.white70),
                                hintText: 'Describe what you did for this mission...',
                                hintStyle: TextStyle(color: Colors.white54),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: Colors.white24),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: Colors.blue[400]!, width: 2),
                                ),
                                filled: true,
                                fillColor: Color(0xFF2A3647),
                              ),
                              style: TextStyle(color: Colors.white),
                              maxLines: 4,
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Please provide a description';
                                }
                                return null;
                              },
                            ),
                            SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _pickImages,
                                    icon: Icon(Icons.photo_library, color: Colors.white),
                                    label: Text(
                                      'Add Images', 
                                      style: TextStyle(
                                        fontFamily: 'Poppins',
                                        color: Colors.white,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.blue[600],
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      padding: EdgeInsets.symmetric(vertical: isTablet ? 16 : 12),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 16),
                                Text(
                                  '${_selectedImages.length} images selected', 
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 16),
                            if (_selectedImages.isNotEmpty) ...[
                              Text(
                                'Selected Images:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold, 
                                  color: Colors.white,
                                  fontFamily: 'Poppins',
                                ),
                              ),
                              SizedBox(height: 8),
                              Container(
                                height: isTablet ? 120 : 100,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _selectedImages.length,
                                  itemBuilder: (context, index) {
                                    return Padding(
                                      padding: EdgeInsets.only(right: 8),
                                      child: Stack(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.file(
                                              _selectedImages[index],
                                              fit: BoxFit.cover,
                                              width: isTablet ? 120 : 100,
                                              height: isTablet ? 120 : 100,
                                            ),
                                          ),
                                          Positioned(
                                            top: 0,
                                            right: 0,
                                            child: IconButton(
                                              icon: Icon(Icons.remove_circle, color: Colors.red),
                                              onPressed: () {
                                                setState(() {
                                                  _selectedImages.removeAt(index);
                                                });
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _submitMission,
                                child: _isLoading
                                    ? CircularProgressIndicator(color: Colors.white)
                                    : Text(
                                        'Submit Mission', 
                                        style: TextStyle(
                                          fontFamily: 'Poppins', 
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                          fontSize: isTablet ? 18 : 16,
                                        ),
                                      ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue[600],
                                  padding: EdgeInsets.symmetric(vertical: isTablet ? 18 : 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
