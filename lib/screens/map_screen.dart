import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// ============================================================================
/// MAP SCREEN (Interactive GPS Street Map & Proximity Radar)
/// ============================================================================
class MapScreen extends StatefulWidget {
  final void Function(Map<String, dynamic> match)? onNewMatchDetected;

  const MapScreen({super.key, this.onNewMatchDetected});

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> {
  // Theme branding colors
  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  // Map controller
  final MapController _mapController = MapController();

  // State management variables
  bool _isLoadingMap = true;
  Position? _myPosition;
  String? _selectedFilter;
  final Set<String> _notifiedMatchIds = {};

  // Stream Subscriptions for real-time tracking
  StreamSubscription<Position>? _positionStreamSub;
  StreamSubscription<DocumentSnapshot>? _myDocSubscription;
  StreamSubscription<QuerySnapshot>? _peersSubscription;

  // Cached data
  Map<String, dynamic>? _myUserData;
  List<Map<String, dynamic>> _matchedUsers = [];

  // Default coordinate (Trimex Colleges / Biñan Laguna fallback)
  static const LatLng _defaultCampusCoord = LatLng(14.3387, 121.0827);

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
    _initializeLocationAndStreams();
  }

  @override
  void dispose() {
    _positionStreamSub?.cancel();
    _myDocSubscription?.cancel();
    _peersSubscription?.cancel();
    super.dispose();
  }

  /// Initial setup: acquires current GPS location and sets up continuous streams
  Future<void> _initializeLocationAndStreams() async {
    await _updateUserLocationAndFetch();
    _startLiveGpsStream();
    _listenToMyProfile();
    _listenToPeerUpdates();
  }

  /// Public method callable from MainLayout
  Future<void> refreshRadar() async {
    await _updateUserLocationAndFetch();
  }

  /// Verifies and requests device GPS permissions
  Future<Position?> _determinePosition() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Location services are disabled.');
        return await Geolocator.getLastKnownPosition();
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('Location permissions are denied.');
          return await Geolocator.getLastKnownPosition();
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Location permissions are permanently denied.');
        return await Geolocator.getLastKnownPosition();
      }

      // Try acquiring current position with a 5-second timeout
      try {
        return await Geolocator.getCurrentPosition(
          desiredAccuracy: kIsWeb ? LocationAccuracy.low : LocationAccuracy.high,
          timeLimit: const Duration(seconds: 5),
        );
      } catch (e) {
        debugPrint('getCurrentPosition timed out or failed ($e), falling back to last known position');
        return await Geolocator.getLastKnownPosition();
      }
    } catch (e) {
      debugPrint('Error determining position: $e');
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// Acquires one-shot GPS coordinates and centers the map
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

        // Persist GPS to Firestore
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'latitude': position.latitude,
          'longitude': position.longitude,
          'lastLocationUpdate': FieldValue.serverTimestamp(),
        });

        // Center map on user (may fail on web if map not ready yet — safe to ignore)
        try {
          _mapController.move(
            LatLng(position.latitude, position.longitude),
            17.5,
          );
        } catch (_) {}
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not refresh location. Please check location permissions.'),
              duration: Duration(seconds: 3),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error updating user location: $e');
    } finally {
      // Always hide the loading bar regardless of success/failure
      if (mounted) {
        setState(() => _isLoadingMap = false);
      }
    }
  }

  /// Continuous GPS Stream: Emits coordinate updates as the user physically walks
  void _startLiveGpsStream() async {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      return;
    }

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2, // Emits an update every 2 meters moved
    );

    _positionStreamSub?.cancel();
    _positionStreamSub = Geolocator.getPositionStream(locationSettings: locationSettings)
        .listen((Position position) {
      if (!mounted) return;

      setState(() {
        _myPosition = position;
      });

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // Sync live GPS coordinates to Firestore
        FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'latitude': position.latitude,
          'longitude': position.longitude,
          'lastLocationUpdate': FieldValue.serverTimestamp(),
        }).catchError((e) {
          debugPrint('Error uploading live GPS stream: $e');
        });
      }

      _recomputeMatches();
    }, onError: (e) {
      debugPrint('Live GPS Stream error: $e');
    });
  }

  /// Listens to changes in current user's profile
  void _listenToMyProfile() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _myDocSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && mounted) {
        _myUserData = snapshot.data();
        _recomputeMatches();
      }
    });
  }

  /// Real-time stream of all visible peers in Firestore
  void _listenToPeerUpdates() {
    _peersSubscription = FirebaseFirestore.instance
        .collection('users')
        .where('isVisible', isEqualTo: true)
        .snapshots()
        .listen((snapshot) {
      if (mounted) {
        _processPeerSnapshots(snapshot.docs);
      }
    }, onError: (e) {
      debugPrint('Error listening to peers stream: $e');
    });
  }

  List<QueryDocumentSnapshot> _lastPeerDocs = [];

  void _processPeerSnapshots(List<QueryDocumentSnapshot> docs) {
    _lastPeerDocs = docs;
    _recomputeMatches();
  }

  /// Computes proximity matches between current user and peers
  void _recomputeMatches() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final myData = _myUserData;
    final List<String> myInterests = List<String>.from(myData?['interests'] ?? []);
    final settings = myData?['discoverySettings'] as Map<String, dynamic>?;
    final double maxDistanceKm = (settings?['maxDistanceKm'] ?? 50.0).toDouble();
    final String genderPref = settings?['genderPreference'] ?? 'Everyone';

    List<Map<String, dynamic>> matches = [];

    for (var doc in _lastPeerDocs) {
      if (doc.id == user.uid) continue;
      final data = doc.data() as Map<String, dynamic>;

      if (data['role'] == 'admin') continue;
      if (data['isSuspended'] == true) continue;

      if (genderPref != 'Everyone') {
        final theirGender = data['gender'] ?? '';
        if (genderPref == 'Women' && theirGender != 'Female') continue;
        if (genderPref == 'Men' && theirGender != 'Male') continue;
      }

      final List<String> theirInterests = List<String>.from(data['interests'] ?? []);
      final shared = myInterests.toSet().intersection(theirInterests.toSet());

      if (shared.isNotEmpty) {
        final theirLat = data['latitude'];
        final theirLon = data['longitude'];

        double? distanceInMeters;
        LatLng? peerCoord;

        if (theirLat != null && theirLon != null) {
          final lat = (theirLat as num).toDouble();
          final lon = (theirLon as num).toDouble();
          peerCoord = LatLng(lat, lon);

          if (_myPosition != null) {
            distanceInMeters = Geolocator.distanceBetween(
              _myPosition!.latitude,
              _myPosition!.longitude,
              lat,
              lon,
            );

            if (distanceInMeters > maxDistanceKm * 1000) continue;
          }
        }

        matches.add({
          'id': doc.id,
          'name': data['name'] ?? 'Unknown',
          'gender': data['gender'] ?? 'Not specified',
          'sharedInterests': shared.toList(),
          'distance': distanceInMeters,
          'coord': peerCoord,
          'photoUrl': data['photoUrl'],
        });
      }
    }

    if (mounted) {
      for (final m in matches) {
        final id = m['id'] as String;
        if (!_notifiedMatchIds.contains(id)) {
          _notifiedMatchIds.add(id);
          widget.onNewMatchDetected?.call(m);
        }
      }

      setState(() {
        _matchedUsers = matches;
        if (_selectedFilter != null && !_allSharedInterests.contains(_selectedFilter)) {
          _selectedFilter = null;
        }
        _isLoadingMap = false;
      });
    }
  }

  /// Sends a connection request to Firestore
  Future<void> _sendInterestRequest(Map<String, dynamic> match) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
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

      final myDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final myName = myDoc.data()?['name'] ?? 'Someone';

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

  /// Displays bottom modal sheet with peer details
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
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  color: primaryPurple,
                  shape: BoxShape.circle,
                  border: Border.all(color: primaryPurple.withValues(alpha: 0.15), width: 3),
                ),
                child: ClipOval(
                  child: match['photoUrl'] != null
                      ? Image.network(match['photoUrl']!, fit: BoxFit.cover)
                      : Center(
                          child: Text(
                            match['name'].toString().substring(0, 2).toUpperCase(),
                            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                match['name'],
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: primaryPurple),
              ),
              const SizedBox(height: 8),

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
                    style: TextStyle(fontSize: 14, color: secondaryPurple, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Wrap(
                spacing: 8.0,
                runSpacing: 6.0,
                children: (match['sharedInterests'] as List).map((i) {
                  return Chip(
                    label: Text(i, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    backgroundColor: secondaryPurple,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    side: BorderSide.none,
                  );
                }).toList(),
              ),
              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => _sendInterestRequest(match),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryPurple,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text(
                    'Send Interest Request',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  /// Centers the map smoothly on current user's GPS position
  void _recenterOnUser() {
    if (_myPosition != null) {
      _mapController.move(
        LatLng(_myPosition!.latitude, _myPosition!.longitude),
        17.5,
      );
    } else {
      _updateUserLocationAndFetch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentCenter = _myPosition != null
        ? LatLng(_myPosition!.latitude, _myPosition!.longitude)
        : _defaultCampusCoord;

    final displayed = _filteredUsers;

    return Scaffold(
      body: Stack(
        children: [
          // ===================================================================
          // LAYER 1: Interactive Real Street Map (100% Free OpenStreetMap)
          // ===================================================================
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: currentCenter,
              initialZoom: 17.5,
              minZoom: 12.0,
              maxZoom: 19.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.flutter_demo_app',
                maxZoom: 19,
              ),

              // Markers Layer: Current User + Live Nearby Peers
              MarkerLayer(
                markers: [
                  // 1. Current User ("YOU") Pin
                  if (_myPosition != null)
                    Marker(
                      point: LatLng(_myPosition!.latitude, _myPosition!.longitude),
                      width: 70,
                      height: 70,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: primaryPurple,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                              ],
                            ),
                            child: const Text(
                              'YOU',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: primaryPurple,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryPurple.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.person, color: Colors.white, size: 20),
                          ),
                        ],
                      ),
                    ),

                  // 2. Peer Markers (Avatar with White Name Tag)
                  ...displayed.where((u) => u['coord'] != null).map((u) {
                    final LatLng coord = u['coord'];
                    final String name = u['name'];
                    final String? photoUrl = u['photoUrl'];

                    return Marker(
                      point: coord,
                      width: 80,
                      height: 80,
                      child: GestureDetector(
                        onTap: () => _onUserTapped(u),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Peer Name Bubble
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1)),
                                ],
                              ),
                              child: Text(
                                name.length > 8 ? '${name.substring(0, 7)}…' : name,
                                style: TextStyle(
                                  color: primaryPurple,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            // Peer Avatar Circle
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: primaryPurple,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: photoUrl != null
                                    ? Image.network(photoUrl, fit: BoxFit.cover)
                                    : Center(
                                        child: Text(
                                          name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),

          // ===================================================================
          // LAYER 2: Top Floating Header (Title + Refresh + Peer Count + Chips)
          // ===================================================================
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Card
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 15,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.near_me_rounded, color: primaryPurple, size: 28),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Radar',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: primaryPurple,
                            ),
                          ),
                          Text(
                            _myPosition != null ? 'Live GPS Active' : 'Acquiring GPS...',
                            style: TextStyle(
                              fontSize: 11,
                              color: _myPosition != null ? Colors.green.shade600 : Colors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: primaryPurple.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${displayed.length} nearby',
                          style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(Icons.refresh_rounded, color: primaryPurple),
                        tooltip: 'Refresh GPS',
                        onPressed: () async {
                          setState(() => _isLoadingMap = true);
                          await _updateUserLocationAndFetch();
                        },
                      ),
                    ],
                  ),
                ),

                // Filter Chips Bar
                if (_allSharedInterests.isNotEmpty)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: const Text('All'),
                            selected: _selectedFilter == null,
                            onSelected: (_) => setState(() => _selectedFilter = null),
                            selectedColor: primaryPurple,
                            backgroundColor: Colors.white.withValues(alpha: 0.9),
                            labelStyle: TextStyle(
                              color: _selectedFilter == null ? Colors.white : primaryPurple,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            checkmarkColor: Colors.white,
                            side: BorderSide(color: primaryPurple, width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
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
                              backgroundColor: Colors.white.withValues(alpha: 0.9),
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : primaryPurple,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              checkmarkColor: Colors.white,
                              side: BorderSide(color: primaryPurple.withValues(alpha: 0.4), width: 1.2),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // ===================================================================
          // LAYER 3: Floating Action Buttons (Recenter + Zoom Controls)
          // ===================================================================
          Positioned(
            right: 16,
            bottom: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Zoom In
                FloatingActionButton.small(
                  heroTag: 'zoom_in_btn',
                  backgroundColor: Colors.white,
                  onPressed: () {
                    final newZoom = _mapController.camera.zoom + 1.0;
                    _mapController.move(_mapController.camera.center, newZoom.clamp(12.0, 19.0));
                  },
                  child: Icon(Icons.add, color: primaryPurple),
                ),
                const SizedBox(height: 8),
                // Zoom Out
                FloatingActionButton.small(
                  heroTag: 'zoom_out_btn',
                  backgroundColor: Colors.white,
                  onPressed: () {
                    final newZoom = _mapController.camera.zoom - 1.0;
                    _mapController.move(_mapController.camera.center, newZoom.clamp(12.0, 19.0));
                  },
                  child: Icon(Icons.remove, color: primaryPurple),
                ),
                const SizedBox(height: 14),
                // Recenter on Me
                FloatingActionButton(
                  heroTag: 'recenter_me_btn',
                  backgroundColor: primaryPurple,
                  tooltip: 'My Location',
                  onPressed: _recenterOnUser,
                  child: const Icon(Icons.my_location_rounded, color: Colors.white),
                ),
              ],
            ),
          ),

          // Loading Indicator
          if (_isLoadingMap)
            Positioned(
              top: 100,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Finding people around you...',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
