import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'ark8_motion_logo.dart';
import 'l10n/ark8_l10n.dart';
import 'l10n/locale_resolve.dart';
import 'screens.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.boot();
  runApp(Ark8App(state: state));
}

class Ark8App extends StatefulWidget {
  const Ark8App({super.key, required this.state});
  final AppState state;

  @override
  State<Ark8App> createState() => _Ark8AppState();
}

class _Ark8AppState extends State<Ark8App> with WidgetsBindingObserver {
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
  void didChangeLocales(List<Locale>? locales) {
    widget.state.refreshSystemLocale(locales);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.state.onAppResumed());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      unawaited(widget.state.onAppPaused());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final state = widget.state;
        Widget home;
        if (!state.ready) {
          home = Scaffold(
            backgroundColor: Ark8Theme.canvas,
            body: const Center(child: Ark8Emblem(size: 168)),
          );
        } else if (state.identity == null) {
          home = OnboardingScreen(state: state);
        } else if (state.locked) {
          home = LockScreen(state: state);
        } else {
          home = Stack(
            children: [
              Column(
                children: [
                  if (state.activeCallPin != null && state.callMinimized) ActiveCallBar(state: state),
                  Expanded(child: MainShell(state: state)),
                ],
              ),
              if (state.incomingCallFrom != null) IncomingCallScreen(state: state),
            ],
          );
        }
        return MaterialApp(
          key: ValueKey('ark8-theme-${state.appThemeId}'),
          title: 'ARK8',
          debugShowCheckedModeBanner: false,
          theme: Ark8Theme.dark(),
          color: Ark8Theme.canvas,
          locale: state.languageOverride == 'system' ? null : Locale(state.resolvedLanguage),
          supportedLocales: [for (final code in supportedLanguages) Locale(code)],
          localeResolutionCallback: (device, supported) {
            final tags = <String>[
              if (device != null) device.toLanguageTag(),
              ...WidgetsBinding.instance.platformDispatcher.locales.map((l) => l.toLanguageTag()),
            ];
            return Locale(resolveLanguage(osLanguageCodes: tags, override: state.languageOverride));
          },
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
          ],
          builder: (context, child) {
            return Directionality(
              textDirection: state.isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: Ark8L10nScope(
                l10n: state.l10n,
                child: Ark8MotionReveal(child: child ?? const SizedBox.shrink()),
              ),
            );
          },
          home: home,
        );
      },
    );
  }
}

