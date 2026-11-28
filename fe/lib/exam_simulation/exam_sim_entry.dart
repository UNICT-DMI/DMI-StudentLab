import 'package:flutter/material.dart';

import 'exam_sim_access.dart';
import 'exam_sim_home_page.dart';

/// Punto d'ingresso dalla scheda «Simulazione Esame» della Home.
///
/// Il modulo è chiuso ([ExamSimAccess]): chi non può aprirlo vede solo un
/// messaggio, e la scheda resta «IN ARRIVO».
Future<void> openExamSimulation(BuildContext context) async {
  if (!ExamSimAccess.canOpen()) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Simulazione esami arriva presto.')),
    );
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const ExamSimHomePage()),
  );
}
