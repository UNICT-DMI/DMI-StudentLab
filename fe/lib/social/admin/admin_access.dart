// Cosa può vedere chi apre il pannello admin.
//
// Flusso: AdminPanelPage, dopo il controllo d'accesso, chiama AdminAccess.load() (GET /admin/permissions/me).
// Il creator vede tutto; un admin vede solo i riquadri e le voci delle aree che il creator gli ha concesso
// (Admin → Ruoli e permessi). Il server ricontrolla sempre: nascondere qui serve solo a non mostrare porte chiuse.
import '../../services/api_service.dart';

class AdminAccess {
  AdminAccess._();

  static bool creator = false;
  static Set<String> areas = <String>{};
  static bool loaded = false;

  static Future<void> load() async {
    try {
      final Map<String, dynamic> data = await ApiService().getMyAdminPermissions();
      creator = data['creator'] == true;
      areas = ((data['areas'] as List?) ?? const <dynamic>[]).map((dynamic a) => a.toString()).toSet();
      loaded = true;
    } catch (_) {
      // Server non ancora aggiornato: si mostra tutto, come prima (il server decide comunque).
      creator = true;
      areas = <String>{};
      loaded = false;
    }
  }

  static bool can(String area) => creator || areas.contains(area);

  /// Riquadri del pannello e voci delle sezioni, per titolo → aree che servono (basta una).
  /// Un titolo che non è qui resta visibile solo al creator.
  static const Map<String, List<String>> _byTitle = <String, List<String>>{
    // riquadri che raccolgono voci di più aree («Da fare» non c'è: lo vede solo il creator)
    'Esercizi': <String>['domande', 'contenuti'],
    'Istituzione': <String>['notizie', 'didattica', 'contenuti', 'gioco', 'moderazione'],
    'Account': <String>['utenti', 'docenti', 'didattica', 'moderazione'],
    // riquadri singoli
    'Materiale': <String>['materiale'],
    'Aggiornamenti dell’app': <String>['app'],
    'Sfondo dell’app': <String>['app'],
    'Sicurezza': <String>['moderazione'],
    // voci
    'Promozioni a docente': <String>['docenti'],
    'Docenti': <String>['docenti'],
    'Insegnamenti dei docenti': <String>['docenti'],
    'Tutor UNICT': <String>['docenti'],
    'Studenti': <String>['utenti'],
    'Voti': <String>['utenti'],
    'Percorsi accademici': <String>['utenti'],
    'Corsi da associare': <String>['didattica'],
    'Domande proposte e segnalate': <String>['domande'],
    'Domande della community': <String>['contenuti'],
    'Recensioni': <String>['moderazione'],
    'News segnalate': <String>['moderazione'],
    'Utenti segnalati': <String>['moderazione'],
    'Gruppi segnalati': <String>['moderazione'],
    'Contenuti dei gruppi': <String>['moderazione'],
    'Bacheche e messaggi': <String>['moderazione'],
    'Banca domande e assegnazioni': <String>['domande'],
    'Dizionario': <String>['contenuti'],
    'Risultati e analisi': <String>['domande'],
    'Simulazione esami': <String>['domande'],
    'Pubblica news': <String>['notizie'],
    'Gestisci news': <String>['notizie'],
    'Fonti degli avvisi': <String>['notizie'],
    'Calendario accademico': <String>['didattica'],
    'Peso delle materie (CFU)': <String>['didattica'],
    'Medaglie': <String>['gioco'],
    'Domini email degli atenei': <String>['didattica'],
    'Atenei, dipartimenti e corsi': <String>['didattica'],
    'Utenti': <String>['utenti'],
    'Blocchi tra utenti': <String>['utenti'],
    'Continuità di accesso': <String>['utenti'],
    'Crea account': <String>['utenti'],
    'Email all’utente': <String>['utenti'],
  };

  static bool showsTitle(String title) {
    if (creator) return true;
    final List<String>? needed = _byTitle[title];
    return needed != null && needed.any(areas.contains);
  }
}
