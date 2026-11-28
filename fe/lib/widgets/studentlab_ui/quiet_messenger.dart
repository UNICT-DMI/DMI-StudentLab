import 'package:flutter/material.dart';

/// Nessun messaggio a comparsa dal basso (SnackBar) in tutta StudentLab.
///
/// Sta sotto MaterialApp (in `builder`), quindi è il ScaffoldMessenger più
/// vicino a ogni pagina, dialogo e foglio: qualunque
/// `ScaffoldMessenger.of(context).showSnackBar(...)` arriva qui e viene tolto
/// prima che si disegni, anche nel codice che verrà scritto in futuro.
///
/// Chi aspetta `controller.closed` riceve subito `SnackBarClosedReason.remove`,
/// quindi nessuna pagina resta bloccata. Errori e conferme si mostrano nella
/// pagina stessa.
class StudentLabQuietMessenger extends ScaffoldMessenger {
  const StudentLabQuietMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _StudentLabQuietMessengerState();
}

class _StudentLabQuietMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> controller = super.showSnackBar(snackBar);
    removeCurrentSnackBar(reason: SnackBarClosedReason.remove);
    return controller;
  }
}
