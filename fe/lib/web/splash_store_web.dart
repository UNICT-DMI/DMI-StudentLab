import 'package:web/web.dart' as web;

/// Salva nel browser (localStorage) l'aspetto della schermata di caricamento.
/// Contiene solo colori e il nome di un'immagine: nessun dato personale.
void saveSplashLook(String json) {
  try {
    web.window.localStorage.setItem('studentlab.splash', json);
  } catch (_) {
    // Browser in modalità privata o memoria piena: index.html usa i colori predefiniti.
  }
}

bool _readySent = false;

/// Dice a index.html che l'app è pronta (finito il controllo iniziale):
/// la scena di caricamento può sfumare. Una volta sola.
void signalAppReady() {
  if (_readySent) return;
  _readySent = true;
  try {
    web.window.dispatchEvent(web.Event('studentlab-ready'));
  } catch (_) {}
}
