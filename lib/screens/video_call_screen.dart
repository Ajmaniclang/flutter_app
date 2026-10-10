import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';

/// ============================================================================
/// VIDEO CALL SCREEN (Objective: Real-Time Video Calling via ZegoCloud)
/// ============================================================================
/// Prerequisites (free at console.zegocloud.com — no credit card needed):
///   1. Create a ZegoCloud project
///   2. Copy the App ID (int)  → replace [YOUR_ZEGO_APP_ID]
///   3. Copy the App Sign (String) → replace [YOUR_ZEGO_APP_SIGN]
///
/// Free tier: 10,000 minutes / month
/// ============================================================================

// ─── PASTE YOUR ZEGOCLOUD CREDENTIALS HERE ──────────────────────────────────
const int _zegoAppId = 1234379510;
const String _zegoAppSign = '9aabd1c7588fa0b01e4e81d75913acc6e8cc90ed60eb807c92a8fe8f01c86eee';
// ─────────────────────────────────────────────────────────────────────────────

class VideoCallScreen extends StatefulWidget {
  /// The Firebase UID of the current user (used as ZegoCloud user ID)
  final String myUid;

  /// Display name shown in the call UI
  final String myName;

  /// A unique room/call ID — we derive this from the chatId so both users
  /// share the same "room" automatically.
  final String callId;

  /// Name of the person being called (shown in the header)
  final String partnerName;

  /// Firestore doc ID for the call_invitations document (to clean up on hang-up)
  final String? callDocId;

  const VideoCallScreen({
    super.key,
    required this.myUid,
    required this.myName,
    required this.callId,
    required this.partnerName,
    this.callDocId,
  });

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  @override
  void dispose() {
    // Mark call as ended in Firestore when navigating away
    if (widget.callDocId != null && widget.callDocId!.isNotEmpty) {
      FirebaseFirestore.instance
          .collection('call_invitations')
          .doc(widget.callDocId)
          .update({'status': 'ended'}).catchError((_) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ZegoUIKitPrebuiltCall(
      // ── ZegoCloud project credentials ──────────────────────────────────────
      appID: _zegoAppId,
      appSign: _zegoAppSign,

      // ── Caller identity (use Firebase UID — must match for both users) ──────
      userID: widget.myUid,
      userName: widget.myName.isNotEmpty ? widget.myName : 'User',

      // ── Room ID — both users must join the same callID ────────────────────
      // We use the chatId so the matched pair share the exact room automatically.
      callID: widget.callId,

      // ── Call configuration ────────────────────────────────────────────────
      config: ZegoUIKitPrebuiltCallConfig.oneOnOneVideoCall()
        ..useSpeakerWhenJoining = true
        ..turnOnMicrophoneWhenJoining = true
        ..turnOnCameraWhenJoining = true
        ..audioVideoView.showSoundWavesInAudioMode = true
        ..bottomMenuBar.buttons = [
          ZegoCallMenuBarButtonName.toggleCameraButton,
          ZegoCallMenuBarButtonName.switchCameraButton,
          ZegoCallMenuBarButtonName.hangUpButton,
          ZegoCallMenuBarButtonName.toggleMicrophoneButton,
          ZegoCallMenuBarButtonName.switchAudioOutputButton,
        ]
        ..avatarBuilder = (context, size, user, extraInfo) {
          // Custom avatar: show the first letter of the user's name
          final name = user?.name ?? '';
          return CircleAvatar(
            backgroundColor: const Color(0xFF5A4FCF),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
          );
        },
      // The prebuilt widget handles hang-up navigation internally.
    );
  }
}
