import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'inbox_screen.dart';
import 'chat_screen.dart';
import 'video_call_screen.dart';
import 'login_screen.dart';
import '../widgets/in_app_notification_banner.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  final Color primaryPurple = const Color(0xFF5A4FCF);

  int _selectedIndex = 0;
  final GlobalKey<MapScreenState> _mapKey = GlobalKey<MapScreenState>();

  InAppNotificationItem? _activeNotification;
  final Set<String> _seenRequestIds = {};
  final Map<String, String> _lastKnownChatMessages = {};
  bool _isInitialChatLoad = true;
  StreamSubscription<QuerySnapshot>? _requestSub;
  StreamSubscription<QuerySnapshot>? _chatSub;
  StreamSubscription<QuerySnapshot>? _callSub;
  StreamSubscription<DocumentSnapshot>? _accountStatusSub;
  bool _isIncomingCallShowing = false;

  late final List<Widget> _screens = [
    MapScreen(
      key: _mapKey,
      onNewMatchDetected: _handleNewMatchDetected,
    ),
    const ProfileScreen(),
    const InboxScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _listenForAccountStatus();
    _listenForIncomingRequests();
    _listenForIncomingMessages();
    _listenForIncomingCalls();
  }

  @override
  void dispose() {
    _accountStatusSub?.cancel();
    _requestSub?.cancel();
    _chatSub?.cancel();
    _callSub?.cancel();
    super.dispose();
  }

  void _listenForAccountStatus() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _accountStatusSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
      if (!doc.exists) return;
      final data = doc.data();
      if (data != null && data['isSuspended'] == true) {
        _accountStatusSub?.cancel();
        _handleSuspendedAccount();
      }
    });
  }

  Future<void> _handleSuspendedAccount() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Your account has been suspended by an administrator.'),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _listenForIncomingMessages() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _chatSub = FirebaseFirestore.instance
        .collection('chats')
        .where('participants', arrayContains: user.uid)
        .snapshots()
        .listen((snapshot) {
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final lastMessage = (data['lastMessage'] ?? '').toString();
        final chatId = doc.id;

        // Skip placeholder welcome message
        if (lastMessage == 'You matched! Say hi 👋' || lastMessage.isEmpty) {
          _lastKnownChatMessages[chatId] = lastMessage;
          continue;
        }

        // Check if message is new
        final prevMessage = _lastKnownChatMessages[chatId];
        _lastKnownChatMessages[chatId] = lastMessage;

        // On first stream load, populate cache without triggering alerts for old messages
        if (_isInitialChatLoad) continue;

        if (prevMessage != null && prevMessage != lastMessage) {
          // Resolve partner name and UID
          final namesMap = data['participantNames'] as Map<String, dynamic>?;
          String senderName = 'Match';
          if (namesMap != null) {
            namesMap.forEach((uid, name) {
              if (uid != user.uid) {
                senderName = name.toString();
              }
            });
          }

          final List<dynamic> participants = data['participants'] ?? [];
          final String senderUid = participants.firstWhere(
            (id) => id.toString().trim() != user.uid.trim(),
            orElse: () => '',
          ).toString();

          _triggerNotification(
            InAppNotificationItem(
              id: 'chat_${chatId}_${DateTime.now().millisecondsSinceEpoch}',
              title: '💬 New message from $senderName',
              body: lastMessage,
              icon: Icons.chat_bubble_rounded,
              accentColor: const Color(0xFF00B4D8),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      chatId: chatId,
                      partnerName: senderName,
                      partnerUid: senderUid,
                    ),
                  ),
                );
              },
            ),
          );
        }
      }

      if (_isInitialChatLoad) {
        _isInitialChatLoad = false;
      }
    });
  }

  // ── Incoming Call Listener ────────────────────────────────────────────────
  void _listenForIncomingCalls() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _callSub = FirebaseFirestore.instance
        .collection('call_invitations')
        .where('calleeId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'ringing')
        .snapshots()
        .listen((snapshot) {
      if (snapshot.docs.isEmpty) return;
      if (_isIncomingCallShowing) return;

      final doc = snapshot.docs.first;
      final data = doc.data();
      final callId = data['callId'] as String? ?? doc.id;
      final callerName = data['callerName'] as String? ?? 'Someone';
      final callDocId = doc.id;

      _isIncomingCallShowing = true;
      _showIncomingCallDialog(callDocId, callId, callerName);
    });
  }

  void _showIncomingCallDialog(String callDocId, String callId, String callerName) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            backgroundColor: const Color(0xFF1A1540),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Pulsing avatar
                  Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF5A4FCF), Color(0xFF8E86E3)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5A4FCF).withOpacity(0.5),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.videocam_rounded, color: Colors.white, size: 40),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    callerName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Incoming Video Call...',
                    style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 14),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Decline button
                      GestureDetector(
                        onTap: () async {
                          await FirebaseFirestore.instance
                              .collection('call_invitations')
                              .doc(callDocId)
                              .update({'status': 'declined'});
                          if (ctx.mounted) Navigator.pop(ctx);
                          _isIncomingCallShowing = false;
                        },
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 28),
                        ),
                      ),
                      // Accept button
                      GestureDetector(
                        onTap: () async {
                          await FirebaseFirestore.instance
                              .collection('call_invitations')
                              .doc(callDocId)
                              .update({'status': 'accepted'});
                          if (ctx.mounted) Navigator.pop(ctx);
                          _isIncomingCallShowing = false;
                          final user = FirebaseAuth.instance.currentUser;
                          if (!mounted || user == null) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VideoCallScreen(
                                myUid: user.uid,
                                myName: user.displayName ?? user.email ?? 'User',
                                callId: callId,
                                partnerName: callerName,
                                callDocId: callDocId,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Color(0xFF4CAF50),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.videocam_rounded, color: Colors.white, size: 28),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).then((_) {
      _isIncomingCallShowing = false;
    });
  }

  void _listenForIncomingRequests() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _requestSub = FirebaseFirestore.instance
        .collection('requests')
        .where('toId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
      for (final doc in snapshot.docs) {
        if (!_seenRequestIds.contains(doc.id)) {
          _seenRequestIds.add(doc.id);
          final data = doc.data();
          final fromName = data['fromName'] ?? 'Someone';
          _triggerNotification(
            InAppNotificationItem(
              id: 'req_${doc.id}',
              title: '💌 Connection Request!',
              body: '$fromName wants to connect with you. Tap to review.',
              icon: Icons.favorite_rounded,
              accentColor: const Color(0xFFFF4081),
              onTap: () {
                setState(() => _selectedIndex = 2); // Switch to Chat/Inbox
              },
            ),
          );
        }
      }
    });
  }

  void _handleNewMatchDetected(Map<String, dynamic> match) {
    final name = match['name'] ?? 'A student';
    final interests = (match['sharedInterests'] as List?)?.cast<String>() ?? [];
    final interestsText = interests.isNotEmpty
        ? 'Shares ${interests.take(2).join(', ')}'
        : 'Shares your interests';

    final double? dist = match['distance'];
    final distText = dist != null
        ? (dist < 1000 ? ' (${dist.toStringAsFixed(0)}m away)' : ' (${(dist / 1000.0).toStringAsFixed(1)}km away)')
        : '';

    _triggerNotification(
      InAppNotificationItem(
        id: 'match_${match['id']}',
        title: '🔔 Nearby Match Detected!',
        body: '$name$distText is nearby! $interestsText.',
        icon: Icons.radar_rounded,
        accentColor: primaryPurple,
        onTap: () {
          if (_selectedIndex != 0) {
            setState(() => _selectedIndex = 0);
          }
        },
      ),
    );
  }

  void _triggerNotification(InAppNotificationItem item) {
    if (!mounted) return;
    setState(() {
      _activeNotification = item;
    });
  }

  void _onItemTapped(int index) {
    if (index == 0 && _selectedIndex != 0) {
      _mapKey.currentState?.refreshRadar();
    }
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final String myUid = user?.uid ?? '';

    return StreamBuilder<QuerySnapshot>(
      stream: myUid.isNotEmpty
          ? FirebaseFirestore.instance
              .collection('requests')
              .where('toId', isEqualTo: myUid)
              .where('status', isEqualTo: 'pending')
              .snapshots()
          : null,
      builder: (context, snapshot) {
        int pendingCount = 0;
        if (snapshot.hasData && snapshot.data != null) {
          pendingCount = snapshot.data!.docs.length;
        }

        return Scaffold(
          body: Stack(
            children: [
              IndexedStack(
                index: _selectedIndex,
                children: _screens,
              ),
              InAppNotificationBanner(
                notification: _activeNotification,
                onDismiss: () {
                  setState(() => _activeNotification = null);
                },
              ),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: BottomNavigationBar(
              currentIndex: _selectedIndex,
              onTap: _onItemTapped,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1A1540)
                  : Colors.white,
              selectedItemColor: primaryPurple,
              unselectedItemColor: Colors.grey.shade400,
              selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
              type: BottomNavigationBarType.fixed,
              elevation: 0,
              items: [
                const BottomNavigationBarItem(
                  icon: Icon(Icons.radio_button_checked),
                  label: 'Map',
                ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.person_outline),
                  label: 'Profile',
                ),
                BottomNavigationBarItem(
                  icon: pendingCount > 0
                      ? Badge(
                          label: Text('$pendingCount'),
                          backgroundColor: Colors.redAccent,
                          child: const Icon(Icons.mail_outline),
                        )
                      : const Icon(Icons.mail_outline),
                  label: 'Chat',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
