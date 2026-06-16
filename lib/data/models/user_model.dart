import 'package:flutter/material.dart';

class UserModel {
  final String id;
  final String email;
  final String username;
  final Color avatarColor;
  final String? googleId;

  const UserModel({
    required this.id,
    required this.email,
    required this.username,
    this.avatarColor = Colors.blue,
    this.googleId,
  });

  String get initial => username.isNotEmpty ? username[0].toUpperCase() : '?';

  UserModel copyWith({
    String? username,
    Color? avatarColor,
    String? googleId,
    bool clearGoogle = false,
  }) {
    return UserModel(
      id: id,
      email: email,
      username: username ?? this.username,
      avatarColor: avatarColor ?? this.avatarColor,
      googleId: clearGoogle ? null : (googleId ?? this.googleId),
    );
  }
}
