import 'package:flutter/material.dart';

/// Space a floating notice keeps above the bottom of the editor while the bottom panel is open:
/// the terminal's key row (^C, ^D, arrows) and the status bar under it, with a margin.
const double terminalKeysClearance = 80;

/// A notice with one action (install a language server, install an APK, open the preview).
///
/// Flutter keeps a SnackBar that has an action on screen until it is dismissed (`persist`
/// defaults to true), and a floating one sits exactly over the terminal's key row: the
/// "pylsp is not installed" notice hid ^C for as long as the project was open. These notices
/// honour their duration, can be closed, and float above the key row when the panel is open.
SnackBar ideNotice(String text, String actionLabel, VoidCallback onAction,
        {required bool panelOpen, Duration duration = const Duration(seconds: 8)}) =>
    SnackBar(
      duration: duration,
      persist: false,
      showCloseIcon: true,
      margin: panelOpen ? const EdgeInsets.fromLTRB(12, 0, 12, terminalKeysClearance) : null,
      content: Text(text),
      action: SnackBarAction(label: actionLabel, onPressed: onAction),
    );
