import 'dart:async';
import 'dart:ui';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'widgets/studentlab_ui/quiet_messenger.dart';
import 'widgets/studentlab_ui/scene_backdrop.dart';
import 'pages/studentlab_intro.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'layers/home.dart';
import 'local_storage/database/database_platform_initializer.dart';
import 'local_storage/local_storage.dart';
import 'services/app_update_service.dart';
import 'theme/app_icon_service.dart';
import 'theme/theme_controller.dart';
import 'package:fe/theme/look_controller.dart';
import 'theme/nightTheme.dart';
import 'widgets/studentlab_wolf_wave.dart';
import 'web/splash_look.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _configureGlobalErrorHandling();

  final Stopwatch avvio = Stopwatch()..start();
  await initializeDatabasePlatform();

  final LocalStorageService localStorage = LocalStorageService();
  if (kIsWeb) {
    // Sul web il database (SQLite in un worker del browser) a volte ci mette molto ad aprirsi.
    // La prima schermata non lo usa: si apre in sottofondo e lo aspetta solo chi ne ha bisogno.
    unawaited(localStorage.initialize().then(
      (_) => _logAvvio('database pronto', avvio),
      onError: (Object e) => _logAvvio('database non aperto: $e', avvio),
    ));
  } else {
    await localStorage.initialize();
  }

  await _applyPreferredSystemUi();

  // Tema scelto su questo dispositivo (Notte se non c'è): va letto prima
  // di disegnare la schermata iniziale, che usa mascotte e colori del tema.
  await StudentLabThemeController.instance.load();
  // v42: mascotte, logo e icona scelti a parte (prima di disegnare la schermata iniziale).
  await StudentLabLook.instance.load();
  // Sul web: index.html ricorda tema e mascotte per la schermata di caricamento.
  rememberSplashLook();
  StudentLabLook.instance.addListener(rememberSplashLook);
  await StudentLabAppIcon.instance.start();

  _logAvvio('prima schermata', avvio);
  runApp(const MyApp());
}

/// Sul web scrive nella console del browser quanto ci mette ogni passo dell'avvio.
void _logAvvio(String cosa, Stopwatch avvio) {
  if (kIsWeb) debugPrint('[avvio] $cosa dopo ${avvio.elapsedMilliseconds} ms');
}

Future<void> _applyPreferredSystemUi() async {
  if (kIsWeb) {
    return;
  }

  if (defaultTargetPlatform == TargetPlatform.android) {
    final AndroidDeviceInfo androidInfo = await DeviceInfoPlugin().androidInfo;

    final int sdkInt = androidInfo.version.sdkInt;

    if (sdkInt >= 36) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
      );

      return;
    }

    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );

    return;
  }

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );
}

void _configureGlobalErrorHandling() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );

    return kReleaseMode;
  };
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _restoreSystemUi();
    }
  }

  Future<void> _restoreSystemUi() async {
    await _applyPreferredSystemUi();
  }

  @override
  Widget build(BuildContext context) {
    final StudentLabThemeController themes = StudentLabThemeController.instance;
    return ListenableBuilder(
      listenable: themes,
      builder: (BuildContext context, Widget? child) => MaterialApp(
        title: 'StudentLab',
        debugShowCheckedModeBanner: false,
        // Nessun messaggio a comparsa dal basso, in tutta l'app.
        // Scena del caricamento (colline, Etna, università) come velo leggerissimo su tutte le schermate.
        builder: (BuildContext context, Widget? child) => Stack(
          fit: StackFit.expand,
          children: <Widget>[
            StudentLabQuietMessenger(child: child ?? const SizedBox.shrink()),
            const StudentLabSceneBackdrop(),
          ],
        ),
        // Con Notte i valori sono quelli di prima. Vedi
        // StudentLabThemeController.buildTheme.
        theme: themes.buildTheme(),
        home: const AppStartupGate(),
      ),
    );
  }
}

class AppStartupGate extends StatefulWidget {
  const AppStartupGate({super.key});

  @override
  State<AppStartupGate> createState() => _AppStartupGateState();
}

class _AppStartupGateState extends State<AppStartupGate> {
  final AppUpdateService _updateService = AppUpdateService();

  bool _loading = true;
  bool _optionalUpdateShown = false;

  /// Introduzione col libro: una volta ogni 24 ore (null = non ancora deciso).
  bool? _introDue;
  bool _introDone = false;

  /// Deciso una volta sola all'avvio: su desktop l'introduzione finisce col
  /// logo e si apre la Home; su smartphone e tablet finisce col lupo.
  bool? _introWithWolf;
  AppUpdateInfo? _pendingOptionalUpdate;
  AppUpdateInfo? _updateInfo;

  @override
  void initState() {
    super.initState();
    _decideIntro();
    _checkApplicationVersion();
  }

  Future<void> _decideIntro() async {
    // Sul web niente introduzione col libro: nel browser si caricherebbe a lungo.
    // Si va subito alla schermata col lupo (_StartupLoadingPage).
    if (kIsWeb) {
      _introDue = false;
      _introDone = true;
      return;
    }
    final bool due = await StudentLabIntroSchedule.isDue();
    if (!mounted) return;
    setState(() {
      _introDue = due;
      if (!due) _introDone = true;
    });
  }

  bool _isDesktop(BuildContext context) {
    if (kIsWeb) return MediaQuery.sizeOf(context).width >= 1000;
    return defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<void> _checkApplicationVersion() async {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }

    try {
      final AppUpdateInfo info = await _updateService.checkForUpdates();

      if (!mounted) {
        return;
      }

      setState(() {
        _updateInfo = info;
        _loading = false;
      });

      if (info.status == AppUpdateStatus.optional && !_optionalUpdateShown) {
        _optionalUpdateShown = true;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          // Durante l'introduzione l'avviso aspetta la fine.
          if (_introDone) {
            _showOptionalUpdate(info);
          } else {
            _pendingOptionalUpdate = info;
          }
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        debugPrint('Controllo aggiornamenti: ${_cleanError(e)}');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _buildStage(context),
    );
  }

  Widget _buildStage(BuildContext context) {
    // Introduzione: si vede tutta e non si salta, anche se il caricamento
    // finisce prima. Intanto il controllo della versione va avanti.
    if (_introDue == null) {
      return const ColoredBox(key: ValueKey<String>('attesa'), color: Color(0xFFF8F4EC), child: SizedBox.expand());
    }
    if (!_introDone) {
      final bool withWolf = _introWithWolf ??= !_isDesktop(context);
      return StudentLabIntro(
        key: const ValueKey<String>('intro'),
        withWolf: withWolf,
        onFinished: () {
          if (mounted) {
            setState(() {
              _introDone = true;
            });
            final AppUpdateInfo? pending = _pendingOptionalUpdate;
            if (pending != null) {
              _pendingOptionalUpdate = null;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _showOptionalUpdate(pending);
              });
            }
          }
        },
      );
    }

    // Sul web: l'app è pronta, la scena di caricamento di index.html può sfumare.
    if (!_loading) signalAppReady();
    if (_loading) {
      return const _StartupLoadingPage(key: ValueKey<String>('caricamento'));
    }

    final AppUpdateInfo? info = _updateInfo;

    if (info?.status == AppUpdateStatus.maintenance) {
      return _MaintenancePage(info: info!, onRetry: _checkApplicationVersion);
    }

    if (info?.status == AppUpdateStatus.required) {
      return _RequiredUpdatePage(
        info: info!,
        onUpdate: () async {
          await _openUpdateUrl(info.updateUrl);
        },
        onRetry: _checkApplicationVersion,
      );
    }

    return const HomePage(key: ValueKey<String>('home'));
  }

  Future<void> _showOptionalUpdate(AppUpdateInfo info) async {
    if (!mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.eleganceDeepNavy,
          title: Text(
            'Aggiornamento disponibile',
            style: TextStyle(color: AppColors.pureWhite),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'È disponibile StudentLab ${info.latestVersion}.',
                style: TextStyle(color: AppColors.white70),
              ),
              if (info.sideloaded) ...[
                const SizedBox(height: 12),
                Text(
                  'Hai installato StudentLab senza Google Play: tocca «Aggiorna», scarica la nuova versione dal sito e installala sopra quella attuale. I tuoi dati restano.',
                  style: TextStyle(color: AppColors.white60, fontSize: 13),
                ),
              ],
              if (info.message.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  info.message,
                  style: TextStyle(color: AppColors.white60, fontSize: 13),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Versione installata: ${info.currentVersion}',
                style: TextStyle(color: AppColors.white38, fontSize: 11),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: const Text('Più tardi'),
            ),
            FilledButton(
              onPressed: info.updateUrl.isEmpty
                  ? null
                  : () async {
                      Navigator.of(dialogContext).pop();

                      await _openUpdateUrl(info.updateUrl);
                    },
              child: const Text('Aggiorna'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openUpdateUrl(String updateUrl) async {
    if (updateUrl.isEmpty) {
      _showMessage('Link di aggiornamento non ancora disponibile.');

      return;
    }

    final Uri? uri = Uri.tryParse(updateUrl);

    if (uri == null) {
      _showMessage('Link di aggiornamento non valido.');

      return;
    }

    final bool opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened && mounted) {
      _showMessage('Impossibile aprire il link di aggiornamento.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _cleanError(Object error) {
    String message = error.toString();

    if (message.startsWith('Exception: ')) {
      message = message.substring('Exception: '.length);
    }

    return message;
  }
}

class _StartupLoadingPage extends StatelessWidget {
  const _StartupLoadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [StudentLabWolfSplash(size: 320), SizedBox(height: 20), StudentLabLoadingBar()],
        ),
      ),
    );
  }
}

class _RequiredUpdatePage extends StatelessWidget {
  final AppUpdateInfo info;
  final Future<void> Function() onUpdate;
  final Future<void> Function() onRetry;

  const _RequiredUpdatePage({
    required this.info,
    required this.onUpdate,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppColors.eleganceMidnight,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AppColors.skyBlue.withValues(alpha: 0.18),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.brandNightBlue,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.system_update_rounded,
                        color: AppColors.skyBlue,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Aggiornamento necessario',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Questa versione di StudentLab non è più supportata.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.60),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    if (info.sideloaded) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Hai installato StudentLab senza Google Play: scarica la nuova versione dal sito e installala sopra quella attuale. I tuoi dati restano.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.white60, fontSize: 13, height: 1.4),
                      ),
                    ],
                    if (info.message.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        info.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.materialSky.withValues(alpha: 0.85),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _VersionRow(
                      label: 'Installata',
                      value: info.currentVersion,
                    ),
                    const SizedBox(height: 8),
                    _VersionRow(
                      label: 'Minima richiesta',
                      value: info.minimumVersion,
                    ),
                    const SizedBox(height: 8),
                    _VersionRow(
                      label: 'Disponibile',
                      value: info.latestVersion,
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: info.updateUrl.isEmpty
                            ? null
                            : () async {
                                await onUpdate();
                              },
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Aggiorna StudentLab'),
                      ),
                    ),
                    if (info.updateUrl.isEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Il download dell\'aggiornamento non è ancora disponibile.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.white38, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () async {
                        await onRetry();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Controlla di nuovo'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MaintenancePage extends StatelessWidget {
  final AppUpdateInfo info;
  final Future<void> Function() onRetry;

  const _MaintenancePage({required this.info, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppColors.eleganceMidnight,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AppColors.skyBlue.withValues(alpha: 0.18),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.construction_rounded,
                      color: AppColors.skyBlue,
                      size: 56,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'StudentLab è in manutenzione',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      info.message.isNotEmpty
                          ? info.message
                          : 'Stiamo effettuando alcuni aggiornamenti. Riprova tra poco.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.60),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await onRetry();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Riprova'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  final String label;
  final String value;

  const _VersionRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppColors.white54, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppColors.materialSky,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
