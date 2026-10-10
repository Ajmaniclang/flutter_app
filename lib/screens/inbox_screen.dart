import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'consent_screen.dart';
import 'chat_screen.dart';

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final String myUid = user?.uid ?? '';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);
    final inputBgColor = isDark
        ? const Color(0xFF1E1A3A)
        : const Color(0xFFF3F2FA);

    if (myUid.isEmpty) {
      return Scaffold(
        backgroundColor: bgColor,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        centerTitle: false,
        title: Text(
          'Inbox',
          style: TextStyle(
            color: primaryPurple,
            fontWeight: FontWeight.bold,
            fontSize: 26,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section 1: Pending Requests (Horizontal)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Interest Requests',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  Icon(Icons.more_horiz, color: secondaryPurple),
                ],
              ),
            ),
            SizedBox(
              height: 120,
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('requests')
                    .where('toId', isEqualTo: myUid)
                    .where('status', isEqualTo: 'pending')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    debugPrint(
                      'Firestore requests stream error: ${snapshot.error}',
                    );
                    return const Center(child: Text('Error loading requests'));
                  }

                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: inputBgColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Text(
                            'No new requests',
                            style: TextStyle(
                              color: secondaryPurple.withOpacity(0.6),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: snapshot.data!.docs.length,
                    itemBuilder: (context, index) {
                      final doc = snapshot.data!.docs[index];
                      final data = doc.data() as Map<String, dynamic>;
                      return _buildRequestAvatar(context, doc.id, data);
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 32),

            // Section 2: Active Matches (Chats)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                'Recent Chats',
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .where('participants', arrayContains: myUid)
                  // Removed orderBy temporarily as it might cause white screen if index is missing
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  debugPrint('Firestore chats stream error: ${snapshot.error}');
                  return const Center(child: Text('Error loading chats'));
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40.0),
                      child: Column(
                        children: [
                          Icon(
                            Icons.chat_bubble_outline,
                            size: 64,
                            color: inputBgColor,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No matches yet. Go find someone on the map!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: secondaryPurple.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: snapshot.data!.docs.length,
                  itemBuilder: (context, index) {
                    final doc = snapshot.data!.docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    return _buildChatTile(context, doc.id, data, myUid);
                  },
                );
              },
            ),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestAvatar(
    BuildContext context,
    String id,
    Map<String, dynamic> data,
  ) {
    final String fromId = data['fromId'] ?? '';
    final String fallbackName = data['fromName'] ?? 'Someone';

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(fromId)
          .snapshots(),
      builder: (context, userSnapshot) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color textColor = isDark ? Colors.white : const Color(0xFF352A85);
        String name = fallbackName;
        String? requestPhotoUrl;
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final userData = userSnapshot.data!.data() as Map<String, dynamic>?;
          name = userData?['name'] ?? fallbackName;
          requestPhotoUrl = userData?['photoUrl'];
        }

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ConsentScreen(
                  requestId: id,
                  senderId: fromId,
                  senderName: name,
                  sharedInterests: List<String>.from(
                    data['sharedInterests'] ?? [],
                  ),
                ),
              ),
            );
          },
          child: Container(
            width: 90,
            margin: const EdgeInsets.only(right: 12),
            child: Column(
              children: [
                Stack(
                  children: [
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: primaryPurple, width: 2),
                        color: Colors.white,
                      ),
                      child: ClipOval(
                        child: requestPhotoUrl != null
                            ? Image.network(
                                requestPhotoUrl,
                                fit: BoxFit.cover,
                                width: 70,
                                height: 70,
                              )
                            : Center(
                                child: Text(
                                  name.isNotEmpty
                                      ? name.substring(0, 1).toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: primaryPurple,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 24,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: primaryPurple,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.favorite,
                          color: Colors.white,
                          size: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  name.split(' ')[0],
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChatTile(
    BuildContext context,
    String chatId,
    Map<String, dynamic> data,
    String myUid,
  ) {
    final namesMap = data['participantNames'];
    String cachedOtherName = 'Match';

    if (namesMap != null && namesMap is Map) {
      namesMap.forEach((uid, name) {
        if (uid.toString().trim() != myUid.trim()) {
          cachedOtherName = name.toString();
        }
      });
    }

    final List<dynamic> participants = data['participants'] ?? [];
    final String otherUid = participants.firstWhere(
      (id) => id.toString().trim() != myUid.trim(),
      orElse: () => '',
    );

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(otherUid)
          .snapshots(),
      builder: (context, userSnapshot) {
        // Define colors based on theme for chat tile
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color textColor = isDark ? Colors.white : const Color(0xFF352A85);
        final Color inputBgColor = isDark ? const Color(0xFF1E1A3A) : const Color(0xFFF3F2FA);
        final Color secondaryPurple = const Color(0xFF8E86E3);
        String otherName = cachedOtherName;
        String? chatPhotoUrl;
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final userData = userSnapshot.data!.data() as Map<String, dynamic>?;
          otherName = userData?['name'] ?? cachedOtherName;
          chatPhotoUrl = userData?['photoUrl'];
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: inputBgColor,
              ),
              child: ClipOval(
                child: chatPhotoUrl != null
                    ? Image.network(
                        chatPhotoUrl,
                        fit: BoxFit.cover,
                        width: 56,
                        height: 56,
                      )
                    : Center(
                        child: Text(
                          otherName.isNotEmpty
                              ? otherName.substring(0, 1).toUpperCase()
                              : '?',
                          style: TextStyle(
                            color: primaryPurple,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                      ),
              ),
            ),
            title: Text(
              otherName,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(
                data['lastMessage'] ?? 'Mutual match! Say hi 👋',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: secondaryPurple.withOpacity(0.7)),
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: Colors.grey,
              size: 18,
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ChatScreen(chatId: chatId, partnerName: otherName, partnerUid: otherUid),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
