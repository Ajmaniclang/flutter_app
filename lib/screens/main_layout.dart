import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'inbox_screen.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  final Color primaryPurple = const Color(0xFF5A4FCF);

  int _selectedIndex = 0;
  final GlobalKey<MapScreenState> _mapKey = GlobalKey<MapScreenState>();

  late final List<Widget> _screens = [
    MapScreen(key: _mapKey),
    const ProfileScreen(),
    const InboxScreen(),
  ];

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
          body: IndexedStack(
            index: _selectedIndex,
            children: _screens,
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
