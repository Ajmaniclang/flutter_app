import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ConsentScreen extends StatelessWidget {
  final String requestId;
  final String senderId;
  final String senderName;
  final List<String> sharedInterests;

  const ConsentScreen({
    super.key,
    required this.requestId,
    required this.senderId,
    required this.senderName,
    required this.sharedInterests,
  });

  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);
  final Color textColor = const Color(0xFF352A85);

  Future<void> _handleResponse(BuildContext context, String status) async {
    try {
      final user = FirebaseAuth.instance.currentUser;

      await FirebaseFirestore.instance
          .collection('requests')
          .doc(requestId)
          .update({'status': status});

      if (status == 'accepted' && user != null) {
        // Create a new chat document
        await FirebaseFirestore.instance.collection('chats').add({
          'participants': [user.uid, senderId],
          'participantNames': {
            user.uid: (await FirebaseFirestore.instance.collection('users').doc(user.uid).get()).data()?['name'] ?? 'Me',
            senderId: senderName,
          },
          'lastMessage': 'You matched! Say hi 👋',
          'lastMessageTime': FieldValue.serverTimestamp(),
        });

        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request Accepted! Chat unlocked.')),
        );
      }

      if (!context.mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: primaryPurple),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Interest request',
          style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          children: [
            const SizedBox(height: 20),
            // Avatar
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F2FA),
                shape: BoxShape.circle,
                border: Border.all(color: primaryPurple.withOpacity(0.1), width: 4),
              ),
              child: Center(
                child: Text(
                  senderName.substring(0, 2).toUpperCase(),
                  style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: primaryPurple),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              senderName,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: textColor),
            ),
            const SizedBox(height: 8),
            Text(
              '42 meters away', // Simulated distance from mockup
              style: TextStyle(fontSize: 16, color: secondaryPurple),
            ),
            const SizedBox(height: 48),

            // Shared Interests
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Shared interests',
                style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: sharedInterests.map((interest) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: primaryPurple,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    interest,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                );
              }).toList(),
            ),

            const Spacer(),
            
            Text(
              'Chat unlocks only when both of you accept. Your decision stays private either way.',
              textAlign: TextAlign.center,
              style: TextStyle(color: secondaryPurple.withOpacity(0.8), fontSize: 13),
            ),
            const SizedBox(height: 32),

            // Actions
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => _handleResponse(context, 'accepted'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryPurple,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: const Text(
                  'Accept request',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton(
                onPressed: () => _handleResponse(context, 'declined'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.redAccent, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text(
                  'Decline',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.redAccent),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
