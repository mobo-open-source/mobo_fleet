import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/utils/safe_image_bytes.dart';

/// The user's photo, name and email.
class ProfileHeaderCard extends StatelessWidget {
  final String name;
  final String email;
  final String? jobFunction;
  final Uint8List? avatar;
  final VoidCallback? onCameraPressed;
  final VoidCallback? onTap;
  final bool showCameraButton;

  const ProfileHeaderCard({
    super.key,
    required this.name,
    required this.email,
    this.jobFunction,
    this.avatar,
    this.onCameraPressed,
    this.onTap,
    this.showCameraButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    /// Odoo's `image_1920` returns `false` (not simply absent) when unset,
    /// and a stale/truncated sync can leave a few garbage bytes behind
    /// either way — both read as "non-null" to a bare `!= null` check, but
    /// neither decodes as an image, which throws an uncaught "Invalid image
    /// data" exception on every frame if handed straight to `Image.memory`.
    final safeAvatar = safeImageBytes(avatar);

    /// `backgroundImage` previously duplicated this same (unguarded) decode
    /// underneath the `Image.memory` below — the two are the same size and
    /// perfectly overlap, so the background was always fully hidden and
    /// only existed as a second place for a bad avatar to throw.
    Widget photoWidget = safeAvatar != null
        ? CircleAvatar(
            radius: 34,
            child: ClipOval(
              child: Image.memory(
                safeAvatar,
                width: 68,
                height: 68,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 68,
                    height: 68,
                    color: isDark ? Colors.grey[700] : Colors.grey[300],
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedUserCircle,
                      color: isDark ? Colors.white70 : Colors.black54,
                      size: 18,
                    ),
                  );
                },
              ),
            ),
          )
        : CircleAvatar(
            radius: 34,
            backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUserCircle,
              size: 30,
              color: isDark ? Colors.grey[500] : Colors.grey[600],
            ),
          );

    final content = Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.primaryColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 90,
            height: 90,
            child: Stack(
              children: [
                Center(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey[200]!, width: 2),
                    ),
                    child: photoWidget,
                  ),
                ),
                if (showCameraButton && onCameraPressed != null)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: InkWell(
                      onTap: onCameraPressed,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xFF4CAF50),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const HugeIcon(
                          icon: HugeIcons.strokeRoundedCamera02,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  name,
                  style: GoogleFonts.manrope(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: GoogleFonts.manrope(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.7,
                      height: 1.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedArrowRight01,
                color: Colors.white,
                size: 20,
              ),
            ),
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(onTap: onTap, child: content);
    }

    return content;
  }
}
