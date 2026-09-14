import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

import 'dart:async';

class MapScreen extends StatefulWidget {
  final void Function(Map<String, dynamic> match)? onNewMatchDetected;

  const MapScreen({super.key, this.onNewMatchDetected});

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> {
  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  bool _isLoadingMap = true;
  List<Map<String, dynamic>> _matchedUsers = [];
  final Set<String> _notifiedMatchIds = {};
  Position? _myPosition;
  String? _selectedFilter; // null means 'All'
  StreamSubscription<DocumentSnapshot>? _userSubscription;

  List<Map<String, dynamic>> get _filteredUsers {
    if (_selectedFilter == null) return _matchedUsers;
    return _matchedUsers.where((u) {
      final interests = u['sharedInterests'] as List;
      return interests.contains(_selectedFilter);
    }).toList();
  }

  Set<String> get _allSharedInterests {
    final Set<String> all = {};
    for (final u in _matchedUsers) {
      all.addAll((u['sharedInterests'] as List).cast<String>());
    }
    return all;
  }

  @override
  void initState() {
    super.initState();
    _updateUserLocationAndFetch();
    _listenToUserChanges();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    super.dispose();
  }

  void _listenToUserChanges() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && mounted) {
        // Trigger a fresh radar calculation whenever user doc changes (interests, discoverySettings, etc.)
        _fetchRadarData();
      }
    }, onError: (e) {
      debugPrint('Error listening to user doc: $e');
    });
  }

  /// Public method callable from parent (e.g. MainLayout on tab tap)
  Future<void> refreshRadar() async {
    await _updateUserLocationAndFetch();
  }

  Future<Position?> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return null;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('Location permissions are denied.');
        return null;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      debugPrint('Location permissions are permanently denied.');
      return null;
    } 

    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  Future<void> _updateUserLocationAndFetch() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoadingMap = false);
      return;
    }

    try {
      Position? position = await _determinePosition();
      if (position != null) {
        _myPosition = position;
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'latitude': position.latitude,
          'longitude': position.longitude,
        });
      }
    } catch (e) {
      debugPrint('Error updating user location: $e');
    }

    await _fetchRadarData();
  }

  Future<void> _fetchRadarData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final myDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!myDoc.exists) {
        if (mounted) setState(() => _isLoadingMap = false);
        return;
      }
      final myData = myDoc.data()!;
      final List<String> myInterests = List<String>.from(myData['interests'] ?? []);

      // Load discovery settings
      final settings = myData['discoverySettings'] as Map<String, dynamic>?;
      final double maxDistanceKm = (settings?['maxDistanceKm'] ?? 50.0).toDouble();
      final String genderPref = settings?['genderPreference'] ?? 'Everyone';

      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('isVisible', isEqualTo: true)
          .get();

      List<Map<String, dynamic>> matches = [];

      for (var doc in querySnapshot.docs) {
        if (doc.id == user.uid) continue;

        final data = doc.data();

        // Exclude administrators from radar discovery
        if (data['role'] == 'admin') continue;

        // Gender filter
        if (genderPref != 'Everyone') {
          final theirGender = data['gender'] ?? '';
          if (genderPref == 'Women' && theirGender != 'Female') continue;
          if (genderPref == 'Men' && theirGender != 'Male') continue;
        }

        final List<String> theirInterests = List<String>.from(data['interests'] ?? []);
        final shared = myInterests.toSet().intersection(theirInterests.toSet());
        
        if (shared.isNotEmpty) {
          double? distanceInMeters;
          final theirLat = data['latitude'];
          final theirLon = data['longitude'];

          if (_myPosition != null && theirLat != null && theirLon != null) {
            distanceInMeters = Geolocator.distanceBetween(
              _myPosition!.latitude,
              _myPosition!.longitude,
              theirLat as double,
              theirLon as double,
            );

            // Distance filter (convert km to meters)
            if (distanceInMeters > maxDistanceKm * 1000) continue;
          }

          // Use the stable hash code of the document ID to give each user a fixed angle/slice on the radar
          final double angle = (doc.id.hashCode % 360) * (pi / 180);

          matches.add({
            'id': doc.id,
            'name': data['name'] ?? 'Unknown',
            'gender': data['gender'] ?? 'Not specified',
            'sharedInterests': shared.toList(),
            'distance': distanceInMeters,
            'angle': angle,
            'photoUrl': data['photoUrl'],
          });
        }
      }

      if (mounted) {
        // Detect any new matches that haven't been notified in this session yet
        for (final m in matches) {
          final id = m['id'] as String;
          if (!_notifiedMatchIds.contains(id)) {
            _notifiedMatchIds.add(id);
            widget.onNewMatchDetected?.call(m);
          }
        }

        setState(() {
          _matchedUsers = matches;
          // If previous filter is no longer in the shared interests, reset to All
          if (_selectedFilter != null && !_allSharedInterests.contains(_selectedFilter)) {
            _selectedFilter = null;
          }
          _isLoadingMap = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching radar data: $e');
      if (mounted) setState(() => _isLoadingMap = false);
    }
  }

  Future<void> _sendInterestRequest(Map<String, dynamic> match) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Check if request already exists
      final existing = await FirebaseFirestore.instance
          .collection('requests')
          .where('fromId', isEqualTo: user.uid)
          .where('toId', isEqualTo: match['id'])
          .get();

      if (existing.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request already sent!'), backgroundColor: Colors.orange),
        );
        Navigator.pop(context);
        return;
      }

      // Get my name (the sender) for the request
      final myDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final myName = myDoc.data()?['name'] ?? 'Someone';

      // Create new request
      await FirebaseFirestore.instance.collection('requests').add({
        'fromId': user.uid,
        'toId': match['id'],
        'fromName': myName,
        'status': 'pending',
        'sharedInterests': match['sharedInterests'],
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Interest request sent to ${match['name']}!'), backgroundColor: primaryPurple),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to send request: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _onUserTapped(Map<String, dynamic> match) {
    final distanceText = match['distance'] != null
        ? (match['distance'] < 1000
            ? '${(match['distance'] as double).toStringAsFixed(0)} meters away'
            : '${((match['distance'] as double) / 1000.0).toStringAsFixed(1)} km away')
        : 'Distance unknown';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: primaryPurple,
                  shape: BoxShape.circle,
                  border: Border.all(color: primaryPurple.withOpacity(0.1), width: 3),
                ),
                child: ClipOval(
                  child: match['photoUrl'] != null
                      ? Image.network(match['photoUrl']!, fit: BoxFit.cover)
                      : Center(
                          child: Text(
                            match['name'].toString().substring(0, 2).toUpperCase(),
                            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Text(match['name'], style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: primaryPurple)),
              const SizedBox(height: 8),

              // Gender & Distance Row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (match['gender'] != null && match['gender'] != 'Not specified') ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: match['gender'] == 'Female'
                            ? const Color(0xFFFFE4EC)
                            : const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            match['gender'] == 'Female' ? Icons.female : Icons.male,
                            size: 16,
                            color: match['gender'] == 'Female'
                                ? const Color(0xFFE91E63)
                                : const Color(0xFF1976D2),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            match['gender'],
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: match['gender'] == 'Female'
                                  ? const Color(0xFFE91E63)
                                  : const Color(0xFF1976D2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    distanceText,
                    style: TextStyle(fontSize: 15, color: secondaryPurple, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8.0,
                children: (match['sharedInterests'] as List).map((i) {
                  return Chip(
                    label: Text(i, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    backgroundColor: secondaryPurple,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    side: BorderSide.none,
                  );
                }).toList(),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: () => _sendInterestRequest(match),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryPurple,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Send Interest Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : const Color(0xFFF5F5FC);

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          // Radar Circles & Grid Background
          Positioned.fill(child: _RadarPainter(isDark: isDark)),

          SafeArea(
            child: Column(
              children: [
                // Top Custom Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Nearby',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: primaryPurple),
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(Icons.refresh_rounded, color: primaryPurple),
                            tooltip: 'Refresh radar',
                            onPressed: () async {
                              setState(() => _isLoadingMap = true);
                              await _updateUserLocationAndFetch();
                            },
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: primaryPurple.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${_filteredUsers.length} nearby',
                              style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Interest Filter Chips
                if (!_isLoadingMap && _allSharedInterests.isNotEmpty)
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        // 'All' chip
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: const Text('All'),
                            selected: _selectedFilter == null,
                            onSelected: (_) => setState(() => _selectedFilter = null),
                            selectedColor: primaryPurple,
                            backgroundColor: Colors.white,
                            labelStyle: TextStyle(
                              color: _selectedFilter == null ? Colors.white : primaryPurple,
                              fontWeight: FontWeight.bold,
                            ),
                            checkmarkColor: Colors.white,
                            side: BorderSide(color: primaryPurple, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
                        // Interest chips
                        ..._allSharedInterests.map((interest) {
                          final isSelected = _selectedFilter == interest;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(interest),
                              selected: isSelected,
                              onSelected: (_) => setState(() =>
                                _selectedFilter = isSelected ? null : interest,
                              ),
                              selectedColor: primaryPurple,
                              backgroundColor: Colors.white,
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : primaryPurple,
                                fontWeight: FontWeight.bold,
                              ),
                              checkmarkColor: Colors.white,
                              side: BorderSide(color: primaryPurple.withOpacity(0.5), width: 1.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),

                Expanded(
                  child: _isLoadingMap 
                    ? Center(child: CircularProgressIndicator(color: primaryPurple))
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final centerX = constraints.maxWidth / 2;
                          final centerY = constraints.maxHeight / 2;
                          // Use the smaller dimension so avatars always fit on screen
                          final maxRadius = (centerX < centerY ? centerX : centerY) - 36;

                          final displayed = _filteredUsers;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // Invisible box to give the Stack its full size
                              SizedBox(
                                width: constraints.maxWidth,
                                height: constraints.maxHeight,
                              ),
                              ...displayed.map((u) {
                                // Calculate radius as a fraction of the available space
                                double radiusFraction = 0.85; // Fallback: near outer edge
                                final double? dist = u['distance'];

                                if (dist != null) {
                                  if (dist < 100) {
                                    // Very close: 15% to 35% of max radius
                                    radiusFraction = 0.15 + (dist / 100.0) * 0.20;
                                  } else if (dist < 500) {
                                    // Medium: 40% to 65% of max radius
                                    radiusFraction = 0.40 + ((dist - 100) / 400.0) * 0.25;
                                  } else {
                                    // Far: 70% to 90% of max radius
                                    double excess = dist - 500;
                                    double cappedExcess = excess > 1500 ? 1500 : excess;
                                    radiusFraction = 0.70 + (cappedExcess / 1500.0) * 0.20;
                                  }
                                }

                                final double radius = maxRadius * radiusFraction;
                                final double angle = u['angle'];
                                final double leftPos = centerX + radius * cos(angle) - 28;
                                final double topPos = centerY + radius * sin(angle) - 28;

                                return Positioned(
                                  top: topPos,
                                  left: leftPos,
                                  child: GestureDetector(
                                    onTap: () => _onUserTapped(u),
                                    child: Container(
                                      width: 56,
                                      height: 56,
                                      decoration: BoxDecoration(
                                        color: primaryPurple,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 3),
                                        boxShadow: [
                                          BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 4)),
                                        ],
                                      ),
                                      child: ClipOval(
                                        child: u['photoUrl'] != null
                                            ? Image.network(u['photoUrl']!, fit: BoxFit.cover, width: 56, height: 56)
                                            : Center(
                                                child: Text(
                                                  u['name'].toString().substring(0, 2).toUpperCase(),
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          );
                        },
                      ),
                ),

                // Bottom Campus Pill
                Padding(
                  padding: const EdgeInsets.only(bottom: 24.0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      color: primaryPurple,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Text(
                      'Trimex Colleges Campus',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends StatelessWidget {
  final bool isDark;
  const _RadarPainter({this.isDark = false});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: RadarBackgroundPainter(isDark: isDark),
    );
  }
}

class RadarBackgroundPainter extends CustomPainter {
  final bool isDark;
  RadarBackgroundPainter({this.isDark = false});

  @override
  void paint(Canvas canvas, Size size) {
    final gridLineColor = isDark ? const Color(0xFF2A2550) : const Color(0xFFE2E0F5);
    final circleColor = isDark ? const Color(0xFF352F6A) : const Color(0xFFE2E0F5);

    final paint = Paint()
      ..color = gridLineColor.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Draw Grid Lines
    for (double i = 0; i < size.width; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += 40) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }

    // Draw Concentric Circles
    final center = Offset(size.width / 2, size.height / 2);
    final circlePaint = Paint()
      ..color = circleColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (double r = 100; r < size.height; r += 150) {
      canvas.drawCircle(center, r, circlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
