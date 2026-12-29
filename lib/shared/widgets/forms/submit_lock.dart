import 'package:flutter/material.dart';

/// Blocks every touch on [child] while [locked] is true — used around create /
/// edit forms during submit so a stray tap can't edit a field, open a picker
/// or navigate away while the save is in flight. Also drops keyboard focus
/// the moment it locks, since an absorbed field would otherwise keep typing.
class SubmitLock extends StatelessWidget {
  final bool locked;
  final Widget child;

  const SubmitLock({super.key, required this.locked, required this.child});

  @override
  Widget build(BuildContext context) {
    if (locked) FocusManager.instance.primaryFocus?.unfocus();
    return AbsorbPointer(absorbing: locked, child: child);
  }
}
