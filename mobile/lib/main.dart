import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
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
          home = const Scaffold(
            backgroundColor: Ark8Theme.canvas,
            body: Center(child: Ark8Emblem(size: 168)),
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
                child: Ark8StartupReveal(child: child ?? const SizedBox.shrink()),
              ),
            );
          },
          home: home,
        );
      },
    );
  }
}

class Ark8StartupReveal extends StatefulWidget {
  const Ark8StartupReveal({super.key, required this.child});
  final Widget child;

  @override
  State<Ark8StartupReveal> createState() => _Ark8StartupRevealState();
}

class _Ark8StartupRevealState extends State<Ark8StartupReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _scale = Tween<double>(begin: 0.92, end: 1).animate(_fade);
    _controller.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Ark8Theme.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (!_done)
            IgnorePointer(
              child: FadeTransition(
                opacity: ReverseAnimation(_fade),
                child: ColoredBox(
                  color: Ark8Theme.canvas,
                  child: Center(
                    child: ScaleTransition(
                      scale: _scale,
                      child: const Ark8Emblem(size: 196),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
