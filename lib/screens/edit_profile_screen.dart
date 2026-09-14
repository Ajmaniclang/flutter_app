import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  bool _isAdmin = false;
  String? _selectedPhotoUrl;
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
          _isLoading = false;
        });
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

  Widget _buildTextField(TextEditingController controller, String label, {String? hintText}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: inputBgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: primaryPurple.withOpacity(0.1)),
          ),
          child: TextField(
            controller: controller,
            style: TextStyle(color: textColor),
            onChanged: (val) {
              if (controller == _photoUrlController) {
                setState(() {
                  _selectedPhotoUrl = val.trim();
                });
              }
            },
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(color: secondaryPurple.withOpacity(0.5)),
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
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: primaryPurple,
        elevation: 0,
        title: Text(_isAdmin ? 'Admin Profile' : 'Edit profile', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
                  // Profile Photo Preview
                  Center(
                    child: Stack(
                      children: [
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            color: inputBgColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: primaryPurple, width: 3),
                          ),
                          child: ClipOval(
                            child: _selectedPhotoUrl != null && _selectedPhotoUrl!.isNotEmpty
                                ? Image.network(
                                    _selectedPhotoUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, _) => Icon(Icons.person, size: 60, color: primaryPurple),
                                  )
                                : Icon(Icons.person, size: 60, color: primaryPurple),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Preset Avatars
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Choose Avatar', style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _presetAvatars.map((url) {
                      final isSelected = _selectedPhotoUrl == url;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedPhotoUrl = url;
                            _photoUrlController.text = url;
                          });
                        },
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? primaryPurple : Colors.transparent,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4),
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
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),

                  _buildTextField(_nameController, _isAdmin ? 'Admin Name / Title' : 'Full Name'),
                  _buildTextField(
                    _schoolController, 
                    _isAdmin ? 'Department / Role' : 'School / Course',
                    hintText: _isAdmin ? 'e.g. IT Department, Campus Admin' : null,
                  ),
                  _buildTextField(
                    _photoUrlController, 
                    'Custom Image URL (Optional)', 
                    hintText: 'https://example.com/avatar.png'
                  ),

                  if (!_isAdmin) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Gender', style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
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
                                color: _selectedGender == 'Male' ? primaryPurple : inputBgColor,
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
                                    color: _selectedGender == 'Male' ? Colors.white : textColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Male',
                                    style: TextStyle(
                                      color: _selectedGender == 'Male' ? Colors.white : textColor,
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
                                color: _selectedGender == 'Female' ? primaryPurple : inputBgColor,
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
                                    color: _selectedGender == 'Female' ? Colors.white : textColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Female',
                                    style: TextStyle(
                                      color: _selectedGender == 'Female' ? Colors.white : textColor,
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
                      child: Text('Interests', style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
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
                              color: isSelected ? primaryPurple : inputBgColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected ? primaryPurple : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              interest,
                              style: TextStyle(
                                color: isSelected ? Colors.white : textColor,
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
                        : const Text('Save Changes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
