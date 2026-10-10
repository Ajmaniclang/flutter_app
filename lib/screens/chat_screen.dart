import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'video_call_screen.dart';

/// ============================================================================
/// CHAT SCREEN (Objective 3: Real-Time In-App Messaging)
/// ============================================================================
/// Purpose:
/// Provides the one-on-one encrypted real-time chat interface unlocked exclusively
/// after mutual consent. Messages are synced instantly via Cloud Firestore.
/// ============================================================================
class ChatScreen extends StatefulWidget {
  // Unique Firestore document ID for this conversation in the 'chats' collection
  final String chatId;
  // Display name of the matched peer
  final String partnerName;
  // UID of the matched peer (needed for call invitation targeting)
  final String partnerUid;

  const ChatScreen({
    super.key,
    required this.chatId,
    required this.partnerName,
    required this.partnerUid,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  // Controller for reading and clearing the message input field
  final TextEditingController _messageController = TextEditingController();
  // Scroll controller to keep newest messages in view
  final ScrollController _scrollController = ScrollController();
  // Subscription to watch call invitation status (caller side)
  StreamSubscription<DocumentSnapshot>? _callStatusSub;
  
  // Theme branding colors
  final Color primaryPurple = const Color(0xFF5A4FCF);
  final Color secondaryPurple = const Color(0xFF8E86E3);

  @override
  void dispose() {
    _callStatusSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Sends a new message to the subcollection 'chats/{chatId}/messages'
  void _sendMessage() async {
    // 1. Guard against empty or whitespace-only messages
    if (_messageController.text.trim().isEmpty) return;

    // 2. Ensure user is authenticated
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final messageText = _messageController.text.trim();
    _messageController.clear();

    try {
      // 3. Add message to the messages subcollection with server timestamp
      await FirebaseFirestore.instance
          .collection('chats')
          .doc(widget.chatId)
          .collection('messages')
          .add({
        'text': messageText,
        'senderId': user.uid,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // 4. Update parent chat doc with preview snippet for the Inbox list
      await FirebaseFirestore.instance.collection('chats').doc(widget.chatId).update({
        'lastMessage': messageText,
        'lastMessageTime': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint("Error sending message: $e");
    }
  }

  /// Initiates a video call via Firestore signaling.
  /// Writes a call_invitations doc, then waits for callee to accept/decline.
  void _startCall(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (widget.partnerUid.isEmpty) return;

    final callDocRef = FirebaseFirestore.instance
        .collection('call_invitations')
        .doc(); // auto-generated ID

    final callId = widget.chatId; // both sides join the same Zego room
    final callerName =
        user.displayName?.isNotEmpty == true ? user.displayName! : (user.email ?? 'User');

    // Write the invitation
    await callDocRef.set({
      'callId': callId,
      'callerId': user.uid,
      'callerName': callerName,
      'calleeId': widget.partnerUid,
      'status': 'ringing',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Show "Calling..." dialog while waiting
    bool dialogOpen = true;
    bool navigated = false;

    // ignore: use_build_context_synchronously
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
                  Container(
                    width: 80,
                    height: 80,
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
                    child: const Icon(Icons.videocam_rounded, color: Colors.white, size: 36),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Calling ${widget.partnerName}...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const CircularProgressIndicator(color: Color(0xFF8E86E3)),
                  const SizedBox(height: 28),
                  TextButton.icon(
                    icon: const Icon(Icons.call_end_rounded, color: Colors.redAccent),
                    label: const Text('Cancel', style: TextStyle(color: Colors.redAccent)),
                    onPressed: () async {
                      dialogOpen = false;
                      await callDocRef.update({'status': 'cancelled'});
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).then((_) {
      dialogOpen = false;
      _callStatusSub?.cancel();
    });

    // Listen for status changes on the doc
    _callStatusSub = callDocRef.snapshots().listen((docSnap) async {
      if (!docSnap.exists) return;
      final status = (docSnap.data() as Map<String, dynamic>)['status'] as String? ?? '';

      if (status == 'accepted' && !navigated) {
        navigated = true;
        _callStatusSub?.cancel();
        if (dialogOpen) {
          dialogOpen = false;
          if (context.mounted) Navigator.pop(context);
        }
        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VideoCallScreen(
              myUid: user.uid,
              myName: callerName,
              callId: callId,
              partnerName: widget.partnerName,
              callDocId: callDocRef.id,
            ),
          ),
        );
      } else if (status == 'declined' || status == 'cancelled') {
        _callStatusSub?.cancel();
        if (dialogOpen) {
          dialogOpen = false;
          if (context.mounted) Navigator.pop(context);
        }
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'declined'
                  ? '${widget.partnerName} declined the call.'
                  : 'Call cancelled.',
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Identify current user to distinguish sent messages from received messages
    final user = FirebaseAuth.instance.currentUser;
    final String myUid = user?.uid ?? '';

    // Dark/Light theme adaptations
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121026) : Colors.white;
    final inputBgColor = isDark ? const Color(0xFF1E1A3A) : const Color(0xFFF3F2FA);
    final textColor = isDark ? Colors.white : const Color(0xFF352A85);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: primaryPurple, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        // Header showing partner avatar initial, name, and online presence
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: inputBgColor,
                shape: BoxShape.circle,
                border: Border.all(color: primaryPurple.withValues(alpha: 0.2)),
              ),
              child: Center(
                child: Text(
                  widget.partnerName.isNotEmpty ? widget.partnerName.substring(0, 1).toUpperCase() : '?',
                  style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.partnerName.isNotEmpty ? widget.partnerName : 'Match',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: textColor, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Row(
                    children: [
                      Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
                      const SizedBox(width: 4),
                      Text('Online', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.videocam_rounded, color: primaryPurple),
            tooltip: 'Video Call',
            onPressed: () => _startCall(context),
          ),
          IconButton(icon: Icon(Icons.info_outline, color: primaryPurple), onPressed: () {}),
        ],
      ),
      body: Column(
        children: [
          // Section 1: Real-Time Messages Stream List
          Expanded(
            child: Container(
              color: isDark ? const Color(0xFF161230) : const Color(0xFFFBFBFF),
              child: StreamBuilder<QuerySnapshot>(
                // Listen to messages sorted newest first
                stream: FirebaseFirestore.instance
                    .collection('chats')
                    .doc(widget.chatId)
                    .collection('messages')
                    .orderBy('timestamp', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) return const Center(child: Text('Error loading messages'));
                  
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    reverse: true, // Auto-scrolls to the newest message at the bottom
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    itemCount: snapshot.data!.docs.length,
                    itemBuilder: (context, index) {
                      final doc = snapshot.data!.docs[index];
                      final data = doc.data() as Map<String, dynamic>;
                      // Determine alignment: right if sent by me, left if received from partner
                      bool isMe = data['senderId'] == myUid;

                      return _buildMessageBubble(data['text'] ?? '', isMe);
                    },
                  );
                },
              ),
            ),
          ),
          
          // Section 2: Bottom Message Input & Send Button Area
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1540) : Colors.white,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 20, offset: const Offset(0, -5)),
              ],
            ),
            child: Row(
              children: [
                // Text input field
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: inputBgColor,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: TextField(
                      controller: _messageController,
                      style: TextStyle(color: textColor),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: TextStyle(color: secondaryPurple.withValues(alpha: 0.4)),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Send button with purple circular background
                GestureDetector(
                  onTap: _sendMessage,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: primaryPurple,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: primaryPurple.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4)),
                      ],
                    ),
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 24),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Builds a customized message bubble aligned by sender
  Widget _buildMessageBubble(String text, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: isMe ? primaryPurple : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E1A3A) : Colors.white),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(24),
            topRight: const Radius.circular(24),
            bottomLeft: Radius.circular(isMe ? 24 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 24),
          ),
          boxShadow: [
            BoxShadow(
              color: isMe ? primaryPurple.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isMe ? Colors.white : (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF352A85)),
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
