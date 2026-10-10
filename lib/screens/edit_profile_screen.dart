import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _schoolController = TextEditingController();
  final TextEditingController _photoUrlController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  bool _isAdmin = false;
  String? _selectedPhotoUrl;
  String? _customPhotoUrl;
  Uint8List? _localImageBytes;
  String _selectedGender = 'Male';

  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);
  final Color inputBgColor = const Color(0xFFF3F2FA);
  final Color textColor = const Color(0xFF352A85);

  final List<String> _allInterests = ['Music', 'Sports', 'Art', 'Gaming', 'Film', 'Tech', 'Food', 'Travel'];
  final Set<String> _selectedInterests = {};

  final List<String> _presetAvatars = [
    'https://api.dicebear.com/7.x/avataaars/png?seed=Felix',
    'https://api.dicebear.com/7.x/avataaars/png?seed=Aneka',
    'https://api.dicebear.com/7.x/avataaars/png?seed=Alexander',
    'https://api.dicebear.com/7.x/avataaars/png?seed=Sophia',
    'https://api.dicebear.com/7.x/bottts/png?seed=Zoe',
    'https://api.dicebear.com/7.x/bottts/png?seed=Lucas',
  ];

  @override
  void initState() {
    super.initState();
    _loadCurrentUserData();
  }

  Future<void> _loadCurrentUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _isAdmin = (data['role'] == 'admin');
          _nameController.text = data['name'] ?? '';
          _schoolController.text = data['school'] ?? '';
          _selectedGender = data['gender'] ?? 'Male';
          _selectedInterests.addAll(List<String>.from(data['interests'] ?? []));
          _selectedPhotoUrl = data['photoUrl'];
          _photoUrlController.text = _selectedPhotoUrl ?? '';
          if (_selectedPhotoUrl != null &&
              _selectedPhotoUrl!.isNotEmpty &&
              !_presetAvatars.contains(_selectedPhotoUrl)) {
            _customPhotoUrl = _selectedPhotoUrl;
          }
          _isLoading = false;
        });
      }
    }
  }

  /// Opens bottom sheet to choose Camera or Gallery
  void _showImagePickerSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF1E1A3A) : Colors.white;
    final sheetTextColor = isDark ? Colors.white : const Color(0xFF352A85);

    showModalBottomSheet(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Change Profile Photo',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: sheetTextColor),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primaryPurple.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.camera_alt_rounded, color: primaryPurple),
                  ),
                  title: const Text('Take a Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Use your device camera'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndUploadPhoto(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primaryPurple.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.photo_library_rounded, color: primaryPurple),
                  ),
                  title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Pick from your photos'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndUploadPhoto(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Cloudinary configuration
  static const String _cloudinaryCloudName = 'fve5jphc';
  static const String _cloudinaryUploadPreset = 'loveradar_preset';

  /// Picks image from Camera or Gallery and uploads it directly to Cloudinary
  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile == null) return; // User canceled

      final bytes = await pickedFile.readAsBytes();

      setState(() {
        _isUploadingPhoto = true;
        _localImageBytes = bytes;
      });

      // Upload to Cloudinary using unsigned preset
      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$_cloudinaryCloudName/image/upload',
      );

      final multipartFile = http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: pickedFile.name,
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = _cloudinaryUploadPreset
        ..fields['folder'] = 'profile_photos'
        ..files.add(multipartFile);

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Cloudinary upload failed: $responseBody');
      }

      final jsonMap = jsonDecode(responseBody) as Map<String, dynamic>;
      final downloadUrl = jsonMap['secure_url'] as String;

      // Automatically update Firestore and text fields
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'photoUrl': downloadUrl,
      });

      if (mounted) {
        setState(() {
          _selectedPhotoUrl = downloadUrl;
          _customPhotoUrl = downloadUrl;
          _photoUrlController.text = downloadUrl;
          _localImageBytes = null;
          _isUploadingPhoto = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile photo uploaded successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error uploading photo: $e');
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
          _localImageBytes = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to upload image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name cannot be empty')));
      return;
    }

    setState(() => _isSaving = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final finalPhotoUrl = _photoUrlController.text.trim().isNotEmpty
          ? _photoUrlController.text.trim()
          : _selectedPhotoUrl;

      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'name': _nameController.text.trim(),
        'school': _schoolController.text.trim(),
        'gender': _selectedGender,
        'interests': _selectedInterests.toList(),
        'photoUrl': finalPhotoUrl,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated successfully!')));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update profile: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    String? hintText,
    required Color inputBg,
    required Color textCol,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: textCol)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: primaryPurple.withValues(alpha: 0.1)),
          ),
          child: TextField(
            controller: controller,
            style: TextStyle(color: textCol),
            onChanged: (val) {
              if (controller == _photoUrlController) {
                setState(() {
                  _selectedPhotoUrl = val.trim();
                });
              }
            },
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(color: secondaryPurple.withValues(alpha: 0.5)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenBgColor = isDark ? const Color(0xFF121026) : Colors.white;
    final currentInputBgColor = isDark ? const Color(0xFF1E1A3A) : const Color(0xFFF3F2FA);
    final currentTextColor = isDark ? Colors.white : const Color(0xFF352A85);

    return Scaffold(
      backgroundColor: screenBgColor,
      appBar: AppBar(
        backgroundColor: primaryPurple,
        elevation: 0,
        title: Text(
          _isAdmin ? 'Admin Profile' : 'Edit profile',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                children: [
                  // ============================================================
                  // Profile Photo Preview + Upload Trigger
                  // ============================================================
                  Center(
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: _isUploadingPhoto ? null : _showImagePickerSheet,
                          child: Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(
                              color: currentInputBgColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: primaryPurple, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: _isUploadingPhoto
                                  ? Center(child: CircularProgressIndicator(color: primaryPurple))
                                  : _localImageBytes != null
                                      ? Image.memory(_localImageBytes!, fit: BoxFit.cover)
                                      : _selectedPhotoUrl != null && _selectedPhotoUrl!.isNotEmpty
                                          ? Image.network(
                                              _selectedPhotoUrl!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, _) =>
                                                  Icon(Icons.person, size: 60, color: primaryPurple),
                                            )
                                          : Icon(Icons.person, size: 60, color: primaryPurple),
                            ),
                          ),
                        ),
                        // Camera Button Badge
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _isUploadingPhoto ? null : _showImagePickerSheet,
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: primaryPurple,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Upload Photo Button
                  TextButton.icon(
                    onPressed: _isUploadingPhoto ? null : _showImagePickerSheet,
                    icon: Icon(Icons.upload_rounded, color: primaryPurple, size: 18),
                    label: Text(
                      _isUploadingPhoto ? 'Uploading photo...' : 'Upload Profile Picture',
                      style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ============================================================
                  // Preset Avatars Section (Keeps cartoon/illustrated avatars)
                  // ============================================================
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Or Choose an Avatar', style: TextStyle(fontWeight: FontWeight.bold, color: currentTextColor)),
                        Text('(Click to select)', style: TextStyle(fontSize: 12, color: secondaryPurple)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      // Determine the list of avatars to display:
                      // If user has a custom uploaded photo or local preview, put it first in the list!
                      final List<Widget> avatarWidgets = [];

                      // 1. Current / Custom Uploaded Photo Avatar Item
                      final hasCustomPhoto = _customPhotoUrl != null && _customPhotoUrl!.isNotEmpty;
                      final isSelectedCustom = (_selectedPhotoUrl == _customPhotoUrl && _customPhotoUrl != null) ||
                          _localImageBytes != null;

                      if (hasCustomPhoto || _localImageBytes != null) {
                        avatarWidgets.add(
                          Tooltip(
                            message: 'My Custom Photo',
                            child: GestureDetector(
                              onTap: () {
                                if (_customPhotoUrl != null) {
                                  setState(() {
                                    _selectedPhotoUrl = _customPhotoUrl;
                                    _photoUrlController.text = _customPhotoUrl!;
                                    _localImageBytes = null;
                                  });
                                }
                              },
                              child: Stack(
                                children: [
                                  Container(
                                    width: 58,
                                    height: 58,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isSelectedCustom ? primaryPurple : Colors.transparent,
                                        width: 3,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: isSelectedCustom
                                              ? primaryPurple.withValues(alpha: 0.25)
                                              : Colors.black.withValues(alpha: 0.05),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: _localImageBytes != null
                                          ? Image.memory(_localImageBytes!, fit: BoxFit.cover)
                                          : Image.network(
                                              _customPhotoUrl!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, _) => const Icon(Icons.person),
                                            ),
                                    ),
                                  ),
                                  if (isSelectedCustom)
                                    Positioned(
                                      bottom: 0,
                                      right: 0,
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: primaryPurple,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.check, size: 12, color: Colors.white),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }

                      // 2. Preset Avatars
                      for (final url in _presetAvatars) {
                        final isSelected = _selectedPhotoUrl == url && _localImageBytes == null;
                        avatarWidgets.add(
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedPhotoUrl = url;
                                _photoUrlController.text = url;
                                _localImageBytes = null;
                              });
                            },
                            child: Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected ? primaryPurple : Colors.transparent,
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4),
                                ],
                              ),
                              child: ClipOval(
                                child: Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, _) => const Icon(Icons.person),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: avatarWidgets,
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  _buildTextField(
                    _nameController,
                    _isAdmin ? 'Admin Name / Title' : 'Full Name',
                    inputBg: currentInputBgColor,
                    textCol: currentTextColor,
                  ),
                  _buildTextField(
                    _schoolController,
                    _isAdmin ? 'Department / Role' : 'School, Work, or Bio',
                    hintText: _isAdmin
                        ? 'e.g. IT Department, Campus Admin'
                        : 'e.g. Trimex - CS Student, Barista, Graphic Designer',
                    inputBg: currentInputBgColor,
                    textCol: currentTextColor,
                  ),
                  _buildTextField(
                    _photoUrlController,
                    'Image URL (Optional link or auto-filled from upload)',
                    hintText: 'https://...',
                    inputBg: currentInputBgColor,
                    textCol: currentTextColor,
                  ),

                  if (!_isAdmin) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Gender', style: TextStyle(fontWeight: FontWeight.bold, color: currentTextColor)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedGender = 'Male'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: _selectedGender == 'Male' ? primaryPurple : currentInputBgColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _selectedGender == 'Male' ? primaryPurple : primaryPurple.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.male,
                                    color: _selectedGender == 'Male' ? Colors.white : currentTextColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Male',
                                    style: TextStyle(
                                      color: _selectedGender == 'Male' ? Colors.white : currentTextColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedGender = 'Female'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: _selectedGender == 'Female' ? primaryPurple : currentInputBgColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _selectedGender == 'Female' ? primaryPurple : primaryPurple.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.female,
                                    color: _selectedGender == 'Female' ? Colors.white : currentTextColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Female',
                                    style: TextStyle(
                                      color: _selectedGender == 'Female' ? Colors.white : currentTextColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Interests', style: TextStyle(fontWeight: FontWeight.bold, color: currentTextColor)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 8.0,
                      children: _allInterests.map((interest) {
                        final isSelected = _selectedInterests.contains(interest);
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selectedInterests.remove(interest);
                              } else {
                                _selectedInterests.add(interest);
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? primaryPurple : currentInputBgColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected ? primaryPurple : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              interest,
                              style: TextStyle(
                                color: isSelected ? Colors.white : currentTextColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),
                  ] else ...[
                    const SizedBox(height: 16),
                  ],

                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryPurple,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: _isSaving
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'Save Changes',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
