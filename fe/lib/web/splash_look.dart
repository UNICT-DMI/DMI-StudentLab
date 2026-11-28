import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/nightTheme.dart';
import '../theme/studentlab_brand.dart';
import 'splash_store_stub.dart' if (dart.library.js_interop) 'splash_store_web.dart';

export 'splash_store_stub.dart' if (dart.library.js_interop) 'splash_store_web.dart' show signalAppReady;

/// Schermata di caricamento coerente con il tema scelto.
///
/// Flusso sul web:
/// 1. all'avvio e a ogni cambio di tema/mascotte [rememberSplashLook] salva nel
///    browser sfondo, mascotte e colori del titolo «StudentLab»;
/// 2. alla visita successiva `web/index.html` li legge e disegna subito la scena
///    di caricamento (colline, università, luna o sole) nei colori del tema;
/// 3. quando l'app ha finito il controllo iniziale chiama [signalAppReady] e la
///    scena sfuma direttamente sull'app.
/// Alla prima visita, senza niente di salvato, index.html usa il tema Oro
/// (quello iniziale dell'app).
void rememberSplashLook() {
  if (!kIsWeb) return;
  String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  saveSplashLook(jsonEncode(<String, Object>{
    'v': 1,
    'bg': hex(AppColors.darkElegance),
    'wolf': StudentLabBrand.wolf,
    'student': StudentLabBrand.studentGradient.map(hex).toList(),
    'lab': StudentLabBrand.labGradient.map(hex).toList(),
    'glow': StudentLabBrand.glow.map(hex).toList(),
  }));
}

/// Barra di caricamento sotto il titolo: un tratto con i colori del bagliore
/// del tema che scorre da sinistra a destra (uguale a quella di index.html).
class StudentLabLoadingBar extends StatefulWidget {
  const StudentLabLoadingBar({super.key});

  @override
  State<StudentLabLoadingBar> createState() => _StudentLabLoadingBarState();
}

class _StudentLabLoadingBarState extends State<StudentLabLoadingBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<Color> glow = StudentLabBrand.glow;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: 120,
        height: 3,
        child: ColoredBox(
          color: glow[1].withValues(alpha: 0.18),
          child: AnimatedBuilder(
            animation: _c,
            builder: (BuildContext context, Widget? child) {
              final double t = Curves.easeInOut.transform(_c.value);
              return Stack(children: <Widget>[
                Positioned(left: -40 + 160 * t, top: 0, bottom: 0, width: 40, child: child!),
              ]);
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(colors: <Color>[glow[0], glow[1]]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
