import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  bool _isLoading = true;
  bool _isSaving = false;

  // Discovery Filters
  double _maxDistanceKm = 10.0;
  RangeValues _ageRange = const RangeValues(18, 30);
  String _genderPreference = 'Everyone'; // Everyone, Women, Men
  
  // Notification Toggles
  bool _matchNotifications = true;
  bool _messageNotifications = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        final settings = data['discoverySettings'] as Map<String, dynamic>?;
        if (settings != null) {
          setState(() {
            _maxDistanceKm = (settings['maxDistanceKm'] ?? 10.0).toDouble();
            _ageRange = RangeValues(
              (settings['minAge'] ?? 18).toDouble(),
              (settings['maxAge'] ?? 30).toDouble(),
            );
            _genderPreference = settings['genderPreference'] ?? 'Everyone';
            _matchNotifications = settings['matchNotifications'] ?? true;
            _messageNotifications = settings['messageNotifications'] ?? true;
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isSaving = true);

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'discoverySettings': {
          'maxDistanceKm': _maxDistanceKm,
          'minAge': _ageRange.start.round(),
          'maxAge': _ageRange.end.round(),
          'genderPreference': _genderPreference,
          'matchNotifications': _matchNotifications,
          'messageNotifications': _messageNotifications,
        },
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Settings saved!'),
          backgroundColor: primaryPurple,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving settings: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : Colors.white;
    final cardColor = isDark ? const Color(0xFF1E1A3A) : const Color(0xFFF3F2FA);
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: primaryPurple,
          elevation: 0,
          title: const Text('Settings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: primaryPurple,
        elevation: 0,
        title: const Text('Discovery Settings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---- DISTANCE RADIUS ----
            _sectionHeader('Discovery Radius', Icons.radar, textColor),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Max Distance', style: TextStyle(color: textColor, fontSize: 15, fontWeight: FontWeight.w600)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: primaryPurple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${_maxDistanceKm.round()} km',
                          style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: primaryPurple,
                      inactiveTrackColor: primaryPurple.withValues(alpha: 0.15),
                      thumbColor: primaryPurple,
                      overlayColor: primaryPurple.withValues(alpha: 0.1),
                      trackHeight: 5,
                    ),
                    child: Slider(
                      min: 1,
                      max: 50,
                      divisions: 49,
                      value: _maxDistanceKm,
                      onChanged: (val) => setState(() => _maxDistanceKm = val),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('1 km', style: TextStyle(color: secondaryPurple, fontSize: 11)),
                      Text('50 km', style: TextStyle(color: secondaryPurple, fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ---- AGE RANGE ----
            _sectionHeader('Age Range', Icons.cake_outlined, textColor),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Preferred Age', style: TextStyle(color: textColor, fontSize: 15, fontWeight: FontWeight.w600)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: primaryPurple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${_ageRange.start.round()} - ${_ageRange.end.round()}',
                          style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: primaryPurple,
                      inactiveTrackColor: primaryPurple.withValues(alpha: 0.15),
                      thumbColor: primaryPurple,
                      overlayColor: primaryPurple.withValues(alpha: 0.1),
                      trackHeight: 5,
                    ),
                    child: RangeSlider(
                      min: 18,
                      max: 60,
                      divisions: 42,
                      values: _ageRange,
                      onChanged: (val) => setState(() => _ageRange = val),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('18', style: TextStyle(color: secondaryPurple, fontSize: 11)),
                      Text('60', style: TextStyle(color: secondaryPurple, fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ---- GENDER PREFERENCE ----
            _sectionHeader('Show Me', Icons.people_outline, textColor),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: ['Everyone', 'Women', 'Men'].map((option) {
                  final isSelected = _genderPreference == option;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _genderPreference = option),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: isSelected ? primaryPurple : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Center(
                          child: Text(
                            option,
                            style: TextStyle(
                              color: isSelected ? Colors.white : secondaryPurple,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 28),

            // ---- NOTIFICATIONS ----
            _sectionHeader('Notifications', Icons.notifications_outlined, textColor),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  _switchTile(
                    'Interest Requests',
                    'Get notified when someone sends you an interest',
                    _matchNotifications,
                    (val) => setState(() => _matchNotifications = val),
                    textColor,
                  ),
                  Divider(height: 1, color: secondaryPurple.withValues(alpha: 0.15)),
                  _switchTile(
                    'Messages',
                    'Get notified when you receive a new message',
                    _messageNotifications,
                    (val) => setState(() => _messageNotifications = val),
                    textColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),

            // ---- SAVE BUTTON ----
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryPurple,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Save Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color textColor) {
    return Row(
      children: [
        Icon(icon, color: primaryPurple, size: 20),
        const SizedBox(width: 8),
        Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor)),
      ],
    );
  }

  Widget _switchTile(String title, String subtitle, bool value, ValueChanged<bool> onChanged, Color textColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textColor)),
                const SizedBox(height: 3),
                Text(subtitle, style: TextStyle(fontSize: 12, color: secondaryPurple)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: primaryPurple,
          ),
        ],
      ),
    );
  }
}
