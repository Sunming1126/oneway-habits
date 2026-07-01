import 'package:flutter/material.dart';

class KeyboardDismissScope extends StatelessWidget {
  final Widget child;

  const KeyboardDismissScope({super.key, required this.child});

  void _dismissKeyboard({Offset? pointerPosition}) {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null) return;

    final focusContext = focus.context;
    final renderObject = focusContext?.findRenderObject();
    if (pointerPosition != null && renderObject is RenderBox) {
      final focusedRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;
      if (focusedRect.contains(pointerPosition)) return;
    }

    focus.unfocus();
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _dismissKeyboard();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) =>
          _dismissKeyboard(pointerPosition: event.position),
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleScroll,
        child: child,
      ),
    );
  }
}
