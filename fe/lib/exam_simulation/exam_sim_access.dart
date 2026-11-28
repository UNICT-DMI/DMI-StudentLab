import 'package:fe/services/auth_session.dart';
import 'package:fe/social/social_models.dart';

/// Chi può aprire «Simulazione esami».
///
/// Il modulo è **chiuso**: nella Home la scheda resta «IN ARRIVO» e si apre
/// solo per l'account con ruolo `creator` (il proprietario di StudentLab),
/// per le prove. Quando sarà pronto per tutti basta mettere
/// [kExamSimulationOpenToAll] a `true`.
///
/// Il controllo è nell'app perché i dati sono solo sul dispositivo: non c'è
/// niente sul server da proteggere. Quando le prove passeranno al server,
/// il permesso andrà controllato anche lì.
const bool kExamSimulationOpenToAll = false;

class ExamSimAccess {
  const ExamSimAccess._();

  static bool canOpen([SocialUser? user]) {
    if (kExamSimulationOpenToAll) return true;
    final SocialUser? current = user ?? AuthSession.instance.currentUser;
    return current != null && current.isCreator;
  }

  /// Chi può aggiungere, modificare, importare e cancellare prove.
  static bool canEdit([SocialUser? user]) => canOpen(user);

  static int get currentUserId => AuthSession.instance.currentUserId ?? 0;
}
