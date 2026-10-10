import 'package:flutter/material.dart';

class PrivacyNoticeDialog extends StatelessWidget {
  final bool showActionButtons;

  const PrivacyNoticeDialog({
    super.key,
    this.showActionButtons = true,
  });

  /// Displays the Privacy Notice dialog and returns true if user agreed, false otherwise.
  static Future<bool> show(BuildContext context, {bool showActionButtons = true}) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: !showActionButtons,
      builder: (ctx) => PrivacyNoticeDialog(showActionButtons: showActionButtons),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    const primaryPurple = Color(0xFF5A4FCF);
    const secondaryPurple = Color(0xFF8E86E3);
    const textColor = Color(0xFF2C2462);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? const Color(0xFF1E1B38) : Colors.white;
    final cardBg = isDark ? const Color(0xFF27234A) : const Color(0xFFF6F5FD);
    final titleColor = isDark ? Colors.white : textColor;
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF4A4468);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      backgroundColor: dialogBg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 680),
        child: Column(
          children: [
            // Header with Gradient & Icon
            Container(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
              decoration: BoxDecoration(
                color: primaryPurple.withValues(alpha: isDark ? 0.25 : 0.08),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(28),
                  topRight: Radius.circular(28),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: primaryPurple,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: primaryPurple.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.shield_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Data Privacy Notice',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Republic Act No. 10173 (DPA of 2012)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: secondaryPurple,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!showActionButtons)
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: secondaryPurple),
                      onPressed: () => Navigator.pop(context),
                    ),
                ],
              ),
            ),

            // Scrollable Legal Notice Content
            Expanded(
              child: Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Introduction
                      Text(
                        'Welcome to LoveRadar! Before creating your account, please review how we collect, use, and protect your personal information in full compliance with the Philippine Data Privacy Act of 2012 (Republic Act No. 10173).',
                        style: TextStyle(fontSize: 13.5, height: 1.5, color: bodyColor),
                      ),
                      const SizedBox(height: 18),

                      // Section 1: Data We Collect
                      _buildSectionCard(
                        icon: Icons.folder_shared_outlined,
                        title: '1. Personal Data We Collect',
                        cardBg: cardBg,
                        primaryPurple: primaryPurple,
                        titleColor: titleColor,
                        bodyColor: bodyColor,
                        items: [
                          'Profile Information: Your full name, campus student email, gender, academic bio/school, profile photos, and personal interests.',
                          'Precise Location (GPS): Real-time device coordinates (latitude & longitude) while using the interactive radar and map.',
                          'Communications: Interest requests sent/received, in-app chat messages, and peer video call signaling data.',
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Section 2: Purpose and Usage
                      _buildSectionCard(
                        icon: Icons.radar_rounded,
                        title: '2. Purpose & How Your Data is Used',
                        cardBg: cardBg,
                        primaryPurple: primaryPurple,
                        titleColor: titleColor,
                        bodyColor: bodyColor,
                        items: [
                          'Campus Proximity Radar: Calculating proximity to peers within your chosen discovery radius on campus.',
                          'Mutual Consent Protocol: In-app chat and video calls are strictly locked until both students mutually accept an interest request.',
                          'Account Moderation: Protecting the campus community against harassment, abuse, or unauthorized access.',
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Section 3: Data Protection & Privacy Safeguards
                      _buildSectionCard(
                        icon: Icons.lock_outline_rounded,
                        title: '3. Privacy Safeguards & Non-Disclosure',
                        cardBg: cardBg,
                        primaryPurple: primaryPurple,
                        titleColor: titleColor,
                        bodyColor: bodyColor,
                        items: [
                          'No Data Selling: We never sell, monetize, or disclose your personal data to commercial third parties or advertisers.',
                          'Location Protection: Your raw GPS coordinates are never displayed publicly. Other users only see approximate distance.',
                          'Ghost Mode Control: You can turn off your radar visibility at any time in Profile Settings to instantly hide yourself from all maps.',
                          'Video Calls: Video and audio calls are peer-to-peer and are never recorded or stored.',
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Section 4: Your Rights under RA 10173
                      _buildSectionCard(
                        icon: Icons.gavel_rounded,
                        title: '4. Your Rights as a Data Subject',
                        cardBg: cardBg,
                        primaryPurple: primaryPurple,
                        titleColor: titleColor,
                        bodyColor: bodyColor,
                        items: [
                          'Right to be Informed of how your information is handled.',
                          'Right to Access & Rectify your personal data anytime in Edit Profile.',
                          'Right to Erasure: Request permanent deletion of your account and stored data.',
                          'Right to Withdraw Consent at any time by toggling visibility off or deactivating your account.',
                        ],
                      ),
                      const SizedBox(height: 16),

                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: primaryPurple.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: primaryPurple.withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, color: primaryPurple, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'By clicking "I Agree", you explicitly consent to the collection, processing, and storage of your personal data as outlined in this agreement.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: titleColor,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Action Buttons
            if (showActionButtons)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: secondaryPurple.withValues(alpha: 0.15))),
                ),
                child: Row(
                  children: [
                    // Disagree Button
                    Expanded(
                      flex: 4,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Colors.redAccent, width: 1.5),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text(
                          'Disagree',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Agree Button
                    Expanded(
                      flex: 6,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
                        label: const Text(
                          'I Agree',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                        ),
                        onPressed: () => Navigator.pop(context, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryPurple,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required IconData icon,
    required String title,
    required Color cardBg,
    required Color primaryPurple,
    required Color titleColor,
    required Color bodyColor,
    required List<String> items,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryPurple.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: primaryPurple, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...items.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• ', style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold, fontSize: 14)),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(fontSize: 12.5, color: bodyColor, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}
