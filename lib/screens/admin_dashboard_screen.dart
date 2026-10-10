import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);
  final Color adminGold = const Color(0xFFFFB300);
  final Color dangerRed = const Color(0xFFE53935);
  final Color successGreen = const Color(0xFF43A047);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final nav = Navigator.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Log out', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Log out of the Admin Panel?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await FirebaseAuth.instance.signOut();
      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
    }
  }

  Future<void> _toggleSuspend(String uid, bool currentlySuspended) async {
    final willBeSuspended = !currentlySuspended;
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'isSuspended': willBeSuspended,
      if (willBeSuspended) 'isVisible': false,
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(currentlySuspended ? 'User restored.' : 'User suspended and hidden from radar.'),
      backgroundColor: currentlySuspended ? successGreen : dangerRed,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  Future<void> _deleteUser(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Account', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
        content: Text('Permanently delete "$name"? Cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await FirebaseFirestore.instance.collection('users').doc(uid).delete();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Account deleted.'),
        backgroundColor: dangerRed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  /// One-time cleanup: sets isVisible = false for every user account.
  /// Accounts will become visible again when they actively log in.
  Future<void> _resetAllVisibility() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset Map Visibility', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'This will hide ALL users from the map.\n\nUsers will reappear automatically when they log in again. Continue?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF5A4FCF), foregroundColor: Colors.white),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    // Show loading
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Resetting visibility...'),
      duration: Duration(seconds: 10),
      behavior: SnackBarBehavior.floating,
    ));

    try {
      final snapshot = await FirebaseFirestore.instance.collection('users').get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snapshot.docs) {
        batch.update(doc.reference, {'isVisible': false});
      }
      await batch.commit();

      if (!mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Done! ${snapshot.docs.length} accounts hidden from map.'),
        backgroundColor: successGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: dangerRed,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  void _showUserDetails(Map<String, dynamic> data, String uid) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E1A3A) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);
    final bool isSuspended = data['isSuspended'] ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, sc) => SingleChildScrollView(
          controller: sc,
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 20),
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundImage: (data['photoUrl'] != null && data['photoUrl'].toString().isNotEmpty) ? NetworkImage(data['photoUrl']) as ImageProvider : null,
                backgroundColor: primaryPurple.withValues(alpha: 0.15),
                child: (data['photoUrl'] == null || data['photoUrl'].toString().isEmpty)
                    ? Text((data['name'] ?? '?').toString().isNotEmpty ? (data['name'] as String).substring(0, 1).toUpperCase() : '?', style: TextStyle(fontSize: 32, color: primaryPurple, fontWeight: FontWeight.bold))
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            Center(child: Text(data['name'] ?? 'Unknown', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: textColor))),
            Center(child: Text(data['email'] ?? '', style: TextStyle(fontSize: 14, color: secondaryPurple))),
            const SizedBox(height: 6),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: isSuspended ? dangerRed.withValues(alpha: 0.12) : successGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(isSuspended ? 'Suspended' : 'Active', style: TextStyle(color: isSuspended ? dangerRed : successGreen, fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ),
            const SizedBox(height: 24),
            _detailRow(Icons.school, 'School', data['school'] ?? 'N/A', textColor),
            _detailRow(Icons.cake, 'Age', data['age']?.toString() ?? 'N/A', textColor),
            _detailRow(Icons.wc, 'Gender', data['gender'] ?? 'N/A', textColor),
            _detailRow(Icons.visibility, 'Radar Visible', (data['isVisible'] ?? true) ? 'Yes' : 'No', textColor),
            if (data['interests'] != null) ...[
              const SizedBox(height: 16),
              Text('Interests', style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 15)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: (data['interests'] as List<dynamic>).map((i) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: primaryPurple.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: primaryPurple.withValues(alpha: 0.3))),
                  child: Text(i.toString(), style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 12)),
                )).toList(),
              ),
            ],
            const SizedBox(height: 32),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () { Navigator.pop(context); _toggleSuspend(uid, isSuspended); },
                  icon: Icon(isSuspended ? Icons.check_circle_outline : Icons.block),
                  label: Text(isSuspended ? 'Restore' : 'Suspend'),
                  style: ElevatedButton.styleFrom(backgroundColor: isSuspended ? successGreen : Colors.orange, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () { Navigator.pop(context); _deleteUser(uid, data['name'] ?? 'this user'); },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                  style: ElevatedButton.styleFrom(backgroundColor: dangerRed, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, Color textColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Icon(icon, size: 18, color: secondaryPurple),
        const SizedBox(width: 10),
        Text('$label: ', style: TextStyle(color: secondaryPurple, fontSize: 14)),
        Expanded(child: Text(value, style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 14))),
      ]),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color accent, Color card, Color text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))],
        border: Border.all(color: accent.withValues(alpha: 0.15)),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: accent, size: 18)),
        const SizedBox(height: 10),
        Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: text)),
        Text(label, style: TextStyle(color: secondaryPurple, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : const Color(0xFFF6F4FF);
    final cardColor = isDark ? const Color(0xFF1E1A3A) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: primaryPurple,
        elevation: 0,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: adminGold, borderRadius: BorderRadius.circular(8)),
            child: const Text('ADMIN', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 1)),
          ),
          const SizedBox(width: 10),
          const Text('LoveRadar Panel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.cleaning_services_rounded, color: Colors.white),
            tooltip: 'Reset Map Visibility',
            onPressed: _resetAllVisibility,
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined, color: Colors.white),
            tooltip: 'Admin Profile',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EditProfileScreen()),
              );
            },
          ),
          IconButton(icon: const Icon(Icons.logout, color: Colors.white), tooltip: 'Log out', onPressed: _logout),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: adminGold,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.people_alt_outlined), text: 'Students'),
            Tab(icon: Icon(Icons.bar_chart_rounded), text: 'Overview'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // TAB 1 - Students
          Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Container(
                decoration: BoxDecoration(color: cardColor, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))]),
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(hintText: 'Search by name or email...', hintStyle: TextStyle(color: secondaryPurple.withValues(alpha: 0.6)), prefixIcon: Icon(Icons.search, color: secondaryPurple), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
                  onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('users').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.people_outline, size: 60, color: secondaryPurple.withValues(alpha: 0.4)),
                      const SizedBox(height: 12),
                      Text('No students registered yet.', style: TextStyle(color: secondaryPurple)),
                    ]));
                  }
                  final docs = snapshot.data!.docs.where((doc) {
                    final d = doc.data() as Map<String, dynamic>;
                    if (d['role'] == 'admin') return false;
                    if (_searchQuery.isEmpty) return true;
                    return (d['name'] ?? '').toString().toLowerCase().contains(_searchQuery) || (d['email'] ?? '').toString().toLowerCase().contains(_searchQuery);
                  }).toList();

                  if (docs.isEmpty) return Center(child: Text('No results for "$_searchQuery"', style: TextStyle(color: secondaryPurple)));

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data() as Map<String, dynamic>;
                      final bool isSuspended = data['isSuspended'] ?? false;
                      return GestureDetector(
                        onTap: () => _showUserDetails(data, doc.id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: isSuspended ? dangerRed.withValues(alpha: 0.3) : Colors.transparent),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
                          ),
                          child: Row(children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundImage: (data['photoUrl'] != null && data['photoUrl'].toString().isNotEmpty) ? NetworkImage(data['photoUrl']) as ImageProvider : null,
                              backgroundColor: primaryPurple.withValues(alpha: 0.12),
                              child: (data['photoUrl'] == null || data['photoUrl'].toString().isEmpty)
                                  ? Text((data['name'] ?? '?').toString().isNotEmpty ? (data['name'] as String).substring(0, 1).toUpperCase() : '?', style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 18))
                                  : null,
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(data['name'] ?? 'Unknown', style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text(data['email'] ?? '', style: TextStyle(color: secondaryPurple, fontSize: 12)),
                              if (data['school'] != null) ...[const SizedBox(height: 2), Text(data['school'], style: TextStyle(color: secondaryPurple.withValues(alpha: 0.7), fontSize: 11))],
                            ])),
                            Column(children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: isSuspended ? dangerRed.withValues(alpha: 0.1) : successGreen.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                                child: Text(isSuspended ? 'Suspended' : 'Active', style: TextStyle(color: isSuspended ? dangerRed : successGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(height: 6),
                              Icon(Icons.chevron_right, color: secondaryPurple, size: 18),
                            ]),
                          ]),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ]),

          // TAB 2 - Overview
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, snapshot) {
              int total = 0, active = 0, suspended = 0, admins = 0;
              if (snapshot.hasData) {
                for (var doc in snapshot.data!.docs) {
                  final d = doc.data() as Map<String, dynamic>;
                  total++;
                  if (d['role'] == 'admin') { admins++; }
                  else if (d['isSuspended'] == true) { suspended++; }
                  else { active++; }
                }
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('App Overview', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: textColor)),
                  const SizedBox(height: 6),
                  Text('Live stats from Firebase', style: TextStyle(color: secondaryPurple, fontSize: 13)),
                  const SizedBox(height: 20),
                  GridView.count(
                    crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.4,
                    children: [
                      _statCard('Total Students', '$total', Icons.people_alt_rounded, primaryPurple, cardColor, textColor),
                      _statCard('Active', '$active', Icons.check_circle_rounded, successGreen, cardColor, textColor),
                      _statCard('Suspended', '$suspended', Icons.block_rounded, dangerRed, cardColor, textColor),
                      _statCard('Admins', '$admins', Icons.admin_panel_settings_rounded, adminGold, cardColor, textColor),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text('Recent Registrations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor)),
                  const SizedBox(height: 12),
                  StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('users').orderBy('createdAt', descending: true).limit(5).snapshots(),
                    builder: (context, rs) {
                      if (!rs.hasData) return const Center(child: CircularProgressIndicator());
                      if (rs.data!.docs.isEmpty) return Text('No registrations yet.', style: TextStyle(color: secondaryPurple));
                      return Column(
                        children: rs.data!.docs.map((doc) {
                          final d = doc.data() as Map<String, dynamic>;
                          final isAdmin = d['role'] == 'admin';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(color: cardColor, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)]),
                            child: Row(children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: (isAdmin ? adminGold : primaryPurple).withValues(alpha: 0.15),
                                child: Text((d['name'] ?? '?').toString().isNotEmpty ? (d['name'] as String).substring(0, 1).toUpperCase() : '?', style: TextStyle(color: isAdmin ? adminGold : primaryPurple, fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(d['name'] ?? 'Unknown', style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 14)),
                                Text(d['email'] ?? '', style: TextStyle(color: secondaryPurple, fontSize: 12)),
                              ])),
                              if (isAdmin) Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: adminGold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                                child: Text('ADMIN', style: TextStyle(color: adminGold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)),
                              ),
                            ]),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ]),
              );
            },
          ),
        ],
      ),
    );
  }
}
