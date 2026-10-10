import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Base brand colors (always the same)
  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  bool _isLoading = true;
  String _name = 'Loading...';
  String _school = 'Loading...';
  List<String> _interests = [];
  bool _isVisible = true;
  String? _photoUrl;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (mounted) {
          if (doc.exists) {
            final data = doc.data()!;
            setState(() {
              _name = data['name'] ?? 'Unknown';
              _school = data['school'] ?? 'Unknown Student';
              _interests = List<String>.from(data['interests'] ?? []);
              _isVisible = data['isVisible'] ?? true;
              _photoUrl = data['photoUrl'];
              _isLoading = false;
            });
          } else {
            debugPrint('Firestore document does not exist for UID: ${user.uid}');
            setState(() {
              _name = 'No Profile Found';
              _school = 'Please re-register or check database';
              _interests = [];
              _photoUrl = null;
              _isLoading = false;
            });
          }
        }
      } catch (e) {
        debugPrint('Error fetching user data: $e');
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleVisibility(bool value) async {
    setState(() => _isVisible = value);
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'isVisible': value});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : Colors.white;
    final inputBgColor = isDark ? const Color(0xFF1E1A3A) : const Color(0xFFF3F2FA);
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: primaryPurple,
        elevation: 0,
        centerTitle: true,
        title: const Text('My profile', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: Colors.white),
            tooltip: 'Discovery Settings',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            // Avatar with camera badge
            GestureDetector(
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                );
                if (result == true) {
                  setState(() => _isLoading = true);
                  _fetchUserData();
                }
              },
              child: Stack(
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: primaryPurple, width: 4),
                      color: inputBgColor,
                    ),
                    child: ClipOval(
                      child: _photoUrl != null && _photoUrl!.isNotEmpty
                          ? Image.network(
                              _photoUrl!,
                              fit: BoxFit.cover,
                              width: 120,
                              height: 120,
                              errorBuilder: (_, __, _) => Center(
                                child: Text(
                                  _name.length >= 2 ? _name.substring(0, 2).toUpperCase() : '??',
                                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: primaryPurple),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                _name.length >= 2 ? _name.substring(0, 2).toUpperCase() : '??',
                                style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: primaryPurple),
                              ),
                            ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: primaryPurple,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4),
                        ],
                      ),
                      child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(_name, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: textColor)),
            const SizedBox(height: 6),
            Text(_school, style: TextStyle(fontSize: 14, color: secondaryPurple)),
            
            const SizedBox(height: 40),

            // Interests
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: inputBgColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('My interests', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor)),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: _interests.map((i) {
                      return Chip(
                        label: Text(i, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        backgroundColor: primaryPurple,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        side: BorderSide.none,
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Visibility
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: inputBgColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Show me on map', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor)),
                        const SizedBox(height: 4),
                        Text('Others can see your location', style: TextStyle(fontSize: 12, color: secondaryPurple)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _isVisible,
                    onChanged: _toggleVisibility,
                    activeThumbColor: primaryPurple,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Dark Mode Switch
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: inputBgColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Dark Mode (Cyber Purple)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor)),
                        const SizedBox(height: 4),
                        Text('Switch to futuristic dark theme', style: TextStyle(fontSize: 12, color: secondaryPurple)),
                      ],
                    ),
                  ),
                  Switch(
                    value: themeNotifier.value == ThemeMode.dark,
                    onChanged: (isDark) {
                      setState(() {
                        updateThemeMode(isDark ? ThemeMode.dark : ThemeMode.light);
                      });
                    },
                    activeThumbColor: primaryPurple,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // Edit Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton(
                onPressed: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                  );
                  if (result == true) {
                    setState(() => _isLoading = true);
                    _fetchUserData();
                  }
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: primaryPurple, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text('Edit profile', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: primaryPurple)),
              ),
            ),
            const SizedBox(height: 24),

            // Logout
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      title: const Text('Log out', style: TextStyle(fontWeight: FontWeight.bold)),
                      content: const Text('Are you sure you want to log out?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
                          child: const Text('Log out'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    final currentUser = FirebaseAuth.instance.currentUser;
                    if (currentUser != null) {
                      try {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(currentUser.uid)
                            .update({
                          'isVisible': false,
                          'lastActive': FieldValue.serverTimestamp(),
                        });
                      } catch (e) {
                        debugPrint('Error hiding user on logout: $e');
                      }
                    }
                    await FirebaseAuth.instance.signOut();
                    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
                  }
                },
                icon: const Icon(Icons.logout, color: Colors.redAccent),
                label: const Text('Log out', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.redAccent, width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
