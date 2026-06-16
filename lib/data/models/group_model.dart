import 'package:flutter/material.dart';
import 'task_model.dart';

class GroupMember {
  final String id;
  final String name;
  final Color color;

  const GroupMember({required this.id, required this.name, required this.color});
}

class GroupModel {
  final String id;
  final String name;
  final Color color;
  final String initial;
  final List<GroupMember> members;
  final int taskCount;
  final int completedCount;
  final List<MessageModel> messages;
  final String joinCode;
  final bool hasPassword;
  final int maxMembers;
  final List<String> memberIds;
  final bool isOwner;
  final bool memberCanCreate;

  const GroupModel({
    required this.id,
    required this.name,
    required this.color,
    required this.initial,
    required this.members,
    required this.taskCount,
    required this.completedCount,
    this.messages = const [],
    this.joinCode = '',
    this.hasPassword = false,
    this.maxMembers = 10,
    this.memberIds = const [],
    this.isOwner = true,
    this.memberCanCreate = false,
  });

  double get progress =>
      taskCount == 0 ? 0 : completedCount / taskCount;

  int get currentMemberCount =>
      memberIds.isNotEmpty ? memberIds.length : members.length;
}
