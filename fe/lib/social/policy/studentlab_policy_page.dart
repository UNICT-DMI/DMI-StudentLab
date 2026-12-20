import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:fe/theme/nightTheme.dart';

/// Esito della presa visione: lo restituisce [StudentLabPolicyPage] quando
/// l'utente conferma durante la registrazione.
class StudentLabPolicyAcceptance {
  final String policyVersion;
  final bool privacyAcknowledged;
  final bool termsAccepted;
  final DateTime acceptedAt;

  const StudentLabPolicyAcceptance({
    required this.policyVersion,
    required this.privacyAcknowledged,
    required this.termsAccepted,
    required this.acceptedAt,
  });
}

/// Informativa sul trattamento dei dati, Termini d'uso e Regole della community.
///
/// È la stessa sostanza delle pagine pubbliche su studentlab.net (privacy,
/// cookie, termini, community, elimina-account), riassunta per l'app.
/// Quando cambia il testo in modo importante:
///   1. alza [policyVersion] e [effectiveDate];
///   2. sul server metti la stessa versione in StudentLab_POLICY_VERSION
///      (il server rifiuta le registrazioni con una versione diversa).
class StudentLabPolicyPage extends StatefulWidget {
  final bool requireAcceptance;

  const StudentLabPolicyPage({super.key, this.requireAcceptance = false});

  /// Versione registrata dal server con l'accettazione: non si mostra all'utente.
  /// Resta 1.0 fino alla pubblicazione; dopo, si alza insieme a StudentLab_POLICY_VERSION sul server.
  static const String policyVersion = '1.0';
  static const String effectiveDate = '28 novembre 2026';
  static const String controllerName = 'Franz Amoroso';
  static const String controllerEmail = 'studentlabdmi@gmail.com';
  static const String siteBase = 'https://studentlab.net';

  @override
  State<StudentLabPolicyPage> createState() => _StudentLabPolicyPageState();
}

class _StudentLabPolicyPageState extends State<StudentLabPolicyPage> {
  final ScrollController _scrollController = ScrollController();

  bool _hasReachedEnd = false;
  bool _privacyAcknowledged = false;
  bool _termsAccepted = false;

  bool get _canContinue => _hasReachedEnd && _privacyAcknowledged && _termsAccepted;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleScroll());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (_hasReachedEnd || !_scrollController.hasClients) return;
    final ScrollPosition position = _scrollController.position;
    final bool reachedEnd =
        position.maxScrollExtent <= 0 || position.pixels >= position.maxScrollExtent - 24;
    if (reachedEnd && mounted) setState(() => _hasReachedEnd = true);
  }

  void _completeAcceptance() {
    if (!_canContinue) return;
    Navigator.pop(
      context,
      StudentLabPolicyAcceptance(
        policyVersion: StudentLabPolicyPage.policyVersion,
        privacyAcknowledged: true,
        termsAccepted: true,
        acceptedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.eleganceMidnight,
        foregroundColor: AppColors.pearlWhite,
        title: const Text('Privacy e note legali'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StudentLabPolicyDocument(
                controller: _scrollController,
                padding: EdgeInsets.fromLTRB(20, 24, 20, widget.requireAcceptance ? 24 : 40),
              ),
            ),
            if (widget.requireAcceptance) _buildAcceptancePanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildAcceptancePanel() {
    final TextStyle label = TextStyle(color: AppColors.pearlWhite, fontSize: 12, fontWeight: FontWeight.w600);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.20), blurRadius: 14, offset: const Offset(0, -4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_hasReachedEnd) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.skyBlue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(Icons.vertical_align_bottom_rounded, color: AppColors.skyBlue, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Scorri fino alla fine del documento per poter confermare.',
                    style: TextStyle(color: AppColors.pearlWhite, fontSize: 12, height: 1.35),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 8),
          ],
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: _privacyAcknowledged,
            onChanged: !_hasReachedEnd ? null : (bool? v) => setState(() => _privacyAcknowledged = v ?? false),
            activeColor: AppColors.skyBlue,
            checkColor: AppColors.eleganceMidnight,
            title: Text('Ho letto l’Informativa sul trattamento dei dati.', style: label),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: _termsAccepted,
            onChanged: !_hasReachedEnd ? null : (bool? v) => setState(() => _termsAccepted = v ?? false),
            activeColor: AppColors.skyBlue,
            checkColor: AppColors.eleganceMidnight,
            title: Text('Accetto i Termini d’uso e le Regole della community di StudentLab.', style: label),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _canContinue ? _completeAcceptance : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.socialBlue,
                foregroundColor: AppColors.pureWhite,
                disabledBackgroundColor: AppColors.socialBlue.withValues(alpha: 0.25),
                disabledForegroundColor: AppColors.pureWhite.withValues(alpha: 0.40),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Continua', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Il testo dell'informativa, usato sia nella registrazione sia dal profilo.
class StudentLabPolicyDocument extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;

  const StudentLabPolicyDocument({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 40),
    this.controller,
  });

  static const String _email = StudentLabPolicyPage.controllerEmail;

  static const List<(String, String)> _links = [
    ('Informativa privacy', '/privacy/'),
    ('Cookie', '/cookie/'),
    ('Termini d’uso', '/termini/'),
    ('Regole della community', '/community/'),
    ('Eliminare l’account', '/elimina-account/'),
  ];

  static Future<void> _open(String path) async {
    final Uri uri = Uri.parse('${StudentLabPolicyPage.siteBase}$path');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Senza browser il testo resta comunque qui sotto, completo.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Fondo bianco in tutti i temi: AppColors.white nei temi chiari diventa il colore del testo.
    return Container(
      color: Colors.white,
      child: ListView(
        controller: controller,
        padding: padding,
        children: [
          const Text(
            'Privacy, Termini d’uso e Regole della community',
            style: TextStyle(color: Color(0xFF111827), fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Aggiornata il ${StudentLabPolicyPage.effectiveDate}',
            style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
          ),
          const SizedBox(height: 14),
          const Text(
            'Le stesse regole, in versione completa, sono anche su studentlab.net:',
            style: TextStyle(color: Color(0xFF4B5563), fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (String label, String path) in _links)
                ActionChip(
                  label: Text(label),
                  avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                  onPressed: () => _open(path),
                  backgroundColor: const Color(0xFFF7EEDC),
                  side: const BorderSide(color: Color(0xFFE7D3A8)),
                  labelStyle: const TextStyle(color: Color(0xFF8A5E1A), fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
            ],
          ),
          const SizedBox(height: 26),
          const _PolicyPart('Informativa sul trattamento dei dati'),
          const _PolicySection(
            title: '1. Chi tratta i tuoi dati',
            body:
                'Titolare del trattamento è Franz Amoroso, sviluppatore di StudentLab. Per tutto ciò che riguarda privacy e dati puoi scrivere a $_email. StudentLab è un progetto indipendente nato al Dipartimento di Matematica e Informatica dell’Università di Catania: non è un servizio ufficiale dell’Università.',
          ),
          const _PolicySection(
            title: '2. Quali dati trattiamo',
            body:
                '• Account: nome, cognome, email, data di nascita, password (salvata solo in forma cifrata), codici di verifica email.\n'
                '• Profilo e percorso di studi: ateneo, dipartimento, corso, livello e anni, materie seguite o insegnate, voti che scegli di inserire, descrizione, disponibilità ad aiutare o a dare lezioni, ruoli (studente, docente, tutor, admin) e stato delle verifiche.\n'
                '• Contenuti che pubblichi: materiale caricato, domande e risposte, recensioni, segnalazioni, contenuti dei gruppi di studio, messaggi delle conversazioni, richieste di materiale, quiz e piani di studio.\n'
                '• Attività nell’app: giorni in cui usi l’app (solo il giorno e l’ora del primo accesso), punti, risultati di esercizi e ripassi, eventi del calendario seguiti, notifiche.\n'
                '• Dispositivo e sicurezza: identificativo del dispositivo creato dall’app, nome del dispositivo, sessioni di accesso, chiavi pubbliche per cifrare i dati tra i tuoi dispositivi.\n'
                '• Dati tecnici: indirizzo IP nei log del server; per chi risponde come ospite, solo un’impronta non reversibile dell’IP contro lo spam.\n'
                '• Assistenza: le segnalazioni di errore che decidi di inviarci e i messaggi dei moduli «Contattaci» e «Segnala un contenuto» del sito (nome, email, messaggio ed eventuale link), usati solo per rispondere e tenuti nella casella di posta di StudentLab il tempo necessario.\n\n'
                'StudentLab non raccoglie posizione, rubrica, foto o video dalla fotocamera, dati di pagamento o dati sanitari. Non usa pubblicità né strumenti di analisi di terze parti e non vende i dati.',
          ),
          const _PolicySection(
            title: '3. Perché li usiamo',
            body:
                'Per creare e gestire l’account e sincronizzare i tuoi dispositivi; per mostrarti dispense, esercitazioni, calendario, appelli e avvisi adatti al tuo percorso; per pubblicare i contenuti che carichi; per verificare docenti, tutor e studenti prima di dare funzioni in più; per continuità di accesso, punti, classifiche e sfide; per sicurezza, prevenzione di abusi e moderazione; per le email di servizio (verifica, recupero password, risposte). La base giuridica è l’esecuzione del servizio che richiedi (art. 6.1.b GDPR), il legittimo interesse alla sicurezza e alla protezione degli utenti (art. 6.1.f) e, quando serve, gli obblighi di legge (art. 6.1.c). Non prendiamo decisioni basate solo su trattamenti automatici.',
          ),
          const _PolicySection(
            title: '4. Chi vede i tuoi dati',
            body:
                'Gli altri utenti vedono il tuo nome, il ruolo, il percorso di studi e quello che pubblichi, secondo le impostazioni del profilo. Data di nascita, email, password, voti non pubblicati e dati tecnici non sono mostrati agli altri utenti. Gli admin di StudentLab vedono i dati necessari per moderare, verificare i ruoli e gestire gli account.',
          ),
          const _PolicySection(
            title: '5. Fornitori tecnici',
            body:
                'I dati sono trattati, solo per far funzionare il servizio, da fornitori che lavorano per conto di StudentLab come responsabili del trattamento: Neon (database), Vercel (server e trasferimento dei file), Google Drive (archivio del materiale pubblicato), MEGA (raccolta temporanea dei file da controllare), Hostinger (invio delle email di servizio e dei messaggi dei moduli del sito), Gmail di Google (casella di posta di StudentLab), Firebase Hosting di Google (sito studentlab.net). Alcuni hanno sede o server fuori dallo Spazio economico europeo, soprattutto negli Stati Uniti: il trasferimento avviene con le garanzie del GDPR (decisione di adeguatezza EU-US Data Privacy Framework o clausole contrattuali tipo). Non condividiamo dati con inserzionisti o broker di dati.',
          ),
          const _PolicySection(
            title: '6. Per quanto tempo',
            body:
                'Account e profilo restano finché l’account è attivo. I contenuti pubblicati restano finché li tieni pubblicati. Codici di verifica e richieste di cambio email solo fino alla scadenza o all’uso. I file in attesa di controllo il tempo necessario a controllarli. I log tecnici per il breve periodo previsto dal fornitore del server; le copie di sicurezza del database vengono sovrascritte automaticamente secondo i cicli del fornitore.',
          ),
          const _PolicySection(
            title: '7. Eliminare l’account',
            body:
                'Puoi eliminare l’account in qualsiasi momento dal tuo profilo («Elimina account») oppure scrivendo a $_email dall’indirizzo del tuo account. Se sei proprietario di gruppi di studio, prima li passi a un altro membro: hai fino a 30 giorni, poi i gruppi senza un nuovo proprietario vengono eliminati e l’eliminazione si completa.\n\n'
                'Si cancellano: dati dell’account e del profilo, percorso, materie, voti, ruoli, gruppi, notifiche, sessioni e dispositivi, chiavi di cifratura, continuità di accesso, punti, risultati di esercizi e ripassi, materiale personale non condiviso (compresi i file).\n'
                'Restano, senza il tuo nome («utente eliminato»): i contenuti condivisi con altri (materiale pubblicato, domande e risposte, recensioni), salvo che tu chieda di toglierli; le decisioni di moderazione, in forma anonima; la registrazione delle versioni accettate di queste regole.',
          ),
          const _PolicySection(
            title: '8. Sicurezza',
            body:
                'Tutte le comunicazioni tra l’app e il server sono cifrate (HTTPS). Le password sono salvate solo come hash e l’accesso sul dispositivo resta nell’archivio sicuro del sistema operativo. Ruoli e permessi sono controllati dal server; i ruoli con più permessi (docente, tutor, admin) si ottengono solo dopo una verifica e possono essere revocati.',
          ),
          const _PolicySection(
            title: '9. I tuoi diritti',
            body:
                'Puoi chiedere di accedere ai tuoi dati, correggerli, cancellarli, limitarne il trattamento, riceverli in un formato leggibile e opporti ai trattamenti basati sul legittimo interesse (artt. 15–22 GDPR). Molte cose le fai direttamente dall’app; per il resto scrivi a $_email dall’indirizzo del tuo account: rispondiamo entro un mese e potremmo chiederti una conferma per proteggerti. Puoi anche presentare reclamo al Garante per la protezione dei dati personali (www.garanteprivacy.it).',
          ),
          const _PolicySection(
            title: '10. Età minima',
            body:
                'StudentLab è pensata per studenti universitari e docenti. Per registrarti devi avere almeno 14 anni: la data di nascita serve a verificarlo. Se scopriamo un account di una persona più giovane, lo eliminiamo.',
          ),
          const _PolicySection(
            title: '11. Dati sul dispositivo e cookie',
            body:
                'L’app salva sul dispositivo solo ciò che serve a funzionare: l’accesso all’account (nell’archivio sicuro), le preferenze (tema, ambiente, filtri), le dispense offline e l’identificativo del dispositivo. Uscire dall’account non cancella le dispense già scaricate: puoi toglierle dall’app o disinstallandola. Sul sito studentlab.net si usano solo strumenti tecnici; tutto il resto parte solo con il tuo consenso (vedi «Cookie»).',
          ),
          const SizedBox(height: 6),
          const _PolicyPart('Termini d’uso'),
          const _PolicySection(
            title: '12. Account',
            body:
                'Dai dati veri e tieni al sicuro la tua password: sei responsabile di quello che succede con il tuo account. Ogni account deve corrispondere a una persona reale; puoi averne più di uno salvato sullo stesso dispositivo. Non usare account di altri e non fingerti un’altra persona.',
          ),
          const _PolicySection(
            title: '13. Ruoli e verifiche',
            body:
                'Docente, tutor e studente verificato danno funzioni in più. Si ottengono con una richiesta e un percorso di riconoscimento da parte di StudentLab, che può chiederti informazioni o documenti. Lo stato della verifica può essere mostrato agli altri utenti. Un ruolo può essere sospeso o revocato se mancano i requisiti o se viene usato male.',
          ),
          const _PolicySection(
            title: '14. Contenuti che carichi',
            body:
                'Restano tuoi. Caricandoli autorizzi StudentLab, gratuitamente, a conservarli e mostrarli agli utenti dentro l’app, nei limiti di come li hai condivisi. Carica solo materiale che hai il diritto di condividere: niente libri, dispense o esami protetti da diritto d’autore senza permesso. Il materiale può essere controllato prima della pubblicazione e tolto se viola queste regole. Se un contenuto viola i tuoi diritti scrivi a $_email.',
          ),
          const _PolicySection(
            title: '15. Uso corretto, sospensione e responsabilità',
            body:
                'Non è permesso usare l’app per scopi illegali, tentare di accedere ad account o dati altrui, aggirare le misure di sicurezza, caricare codice dannoso, raccogliere dati di altri utenti, manipolare verifiche o recensioni, fare pubblicità o spam. In caso di violazioni possiamo togliere contenuti, limitare funzioni o sospendere l’account, di norma dopo un avviso. StudentLab è offerta così com’è: date, appelli e avvisi vanno verificati sui canali ufficiali dell’ateneo e il materiale caricato dagli utenti va controllato con le fonti ufficiali. Si applica la legge italiana.',
          ),
          const SizedBox(height: 6),
          const _PolicyPart('Regole della community'),
          const _PolicySection(
            title: '16. Cosa sì, cosa no',
            body:
                'Sì: materiale tuo o condivisibile, con titolo chiaro e nella materia giusta; domande e risposte chiare e rispettose; critiche costruttive.\n'
                'No: insulti, molestie, minacce, discriminazioni, contenuti d’odio o sessualmente espliciti; dati personali di altre persone (telefono, indirizzo, matricola, voti altrui, foto senza consenso); materiale protetto senza permesso, soluzioni di esami in corso, aiuti per copiare; spam, pubblicità, link ingannevoli, virus; fingersi un’altra persona, un docente o un tutor.',
          ),
          const _PolicySection(
            title: '17. Segnalare',
            body:
                'Su avvisi, gruppi, conversazioni, profili e domande c’è il comando «Segnala»: le segnalazioni arrivano agli admin, che decidono se togliere il contenuto. Puoi anche bloccare un utente. Senza l’app, o per il materiale, usa il modulo «Segnala un contenuto» su studentlab.net/segnala. Per i casi urgenti scrivi a $_email. Chi non rispetta le regole riceve, secondo la gravità, un avviso, una limitazione o la sospensione; i ruoli di docente e tutor possono essere revocati.',
          ),
          const SizedBox(height: 6),
          const _PolicyPart('Modifiche e accettazione'),
          const _PolicySection(
            title: '18. Se queste regole cambiano',
            body:
                'Se cambiano in modo importante, l’app te lo mostra e ti chiede di leggerle e accettarle di nuovo. La data dell’ultimo aggiornamento è sempre in cima a questa pagina.',
          ),
          const _PolicySection(
            title: '19. Presa visione',
            body:
                'Per completare la registrazione scorri tutto il documento: solo alla fine si attivano le due conferme, con cui dichiari di aver letto l’Informativa sul trattamento dei dati e di accettare i Termini d’uso e le Regole della community.',
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF7EEDC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE7D3A8)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Titolare del trattamento',
                    style: TextStyle(color: Color(0xFF111827), fontSize: 14, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Text(StudentLabPolicyPage.controllerName, style: TextStyle(color: Color(0xFF374151), fontSize: 13)),
                SizedBox(height: 4),
                SelectableText(StudentLabPolicyPage.controllerEmail,
                    style: TextStyle(color: Color(0xFF8A5E1A), fontSize: 13, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('studentlab.net/legal', style: TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicyPart extends StatelessWidget {
  final String title;

  const _PolicyPart(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.only(bottom: 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFD9AE62), width: 2))),
        child: Text(title,
            style: const TextStyle(color: Color(0xFF121A33), fontSize: 19, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  final String title;
  final String body;

  const _PolicySection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF111827), fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(color: Color(0xFF4B5563), fontSize: 13, height: 1.6)),
        ],
      ),
    );
  }
}
