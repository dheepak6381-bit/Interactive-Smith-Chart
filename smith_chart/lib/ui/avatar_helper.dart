import 'package:flutter/material.dart';

class AvatarHelper {
  static const List<IconData> avatars = [
    Icons.person,
    Icons.face,
    Icons.emoji_emotions,
    Icons.pets,
    Icons.rocket_launch,
    Icons.computer,
    Icons.school,
    Icons.psychology,
  ];

  static const List<Color> colors = [
    Color(0xFF6200EE),
    Color(0xFF00FF88),
    Color(0xFFFF3366),
    Color(0xFF00D4FF),
    Color(0xFFFFC107),
    Color(0xFFFF5722),
    Color(0xFF9C27B0),
    Color(0xFF4CAF50),
  ];

  static Widget getAvatar(int index, {double size = 40}) {
    if (index < 0) index = 0;
    final idx = index % avatars.length;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors[idx].withValues(alpha: 0.2),
        shape: BoxShape.circle,
        border: Border.all(color: colors[idx].withValues(alpha: 0.5), width: 2),
      ),
      child: Center(
        child: Icon(avatars[idx], color: colors[idx], size: size * 0.6),
      ),
    );
  }
}
