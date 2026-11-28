// Indirizzi del sito di StudentLab: si cambiano SOLO qui.
// Server che riceve i moduli «Contattaci» e «Segnala un contenuto».
window.STUDENTLAB_API = 'https://dmi-student-lab.vercel.app';

window.STUDENTLAB_DOWNLOADS = {
  // Badge ufficiale di Google Play (scaricato da https://play.google.com/intl/it/badges/).
  playBadge: '/sito/google-play-badge.png',
  packageId: 'net.studentlab.app',

  // Negozi ufficiali. null = «In arrivo». Il link messo nell'Admin Panel («Aggiornamenti dell'app»)
  // vale anche qui: quando inserisci lì il link di Google Play, il sito lo usa da solo.
  stores: {
    android: { url: null /* 'https://play.google.com/store/apps/details?id=net.studentlab.app' */ },
    ios:     { url: null }
  },

  // I file (APK, Linux…) stanno su GitHub Releases: gratis, senza limiti di traffico. Il sito accetta
  // solo indirizzi che iniziano così.
  releases: 'https://github.com/FranzAmoroso/studentlab-releases/releases/download/',

  // File scaricabili. Compaiono solo se il file c'è davvero.
  //   minOs: versione minima del sistema · arch: processori supportati (arm64, arm, x64, x86)
  builds: {
    // L'APK universale (va su tutti i processori). pubblica_sito.sh --apk lo carica su GitHub Releases e
    // scrive /download/apk.json con indirizzo, versione, peso, impronta SHA-256 e Android minimo.
    android: { url: null, info: '/download/apk.json', minOs: 7, arch: ['arm64', 'arm', 'x64', 'x86'], ext: '.apk' },
    windows: { url: null, minOs: 10, arch: ['x64'], ext: '.exe' },
    macos:   { url: null, minOs: 11, arch: ['arm64', 'x64'], ext: '.dmg' },
    linux:   { url: null, info: '/download/linux.json', arch: ['x64'], ext: '.tar.gz' },
    // Versione web: l'app Flutter su studentlab.net, si apre nel browser.
    web:     { url: '/', web: true }
  }
};
