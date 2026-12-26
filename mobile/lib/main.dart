import 'package:material_ui/material_ui.dart';
import 'app_state.dart';
import 'screens.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.boot();
  runApp(Ark8App(state: state));
}

class Ark8App extends StatelessWidget {
  const Ark8App({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        Widget home;
        if (!state.ready) {
          home = const Scaffold(body: Center(child: CircularProgressIndicator()));
        } else if (state.identity == null) {
          home = OnboardingScreen(state: state);
        } else if (state.locked) {
          home = LockScreen(state: state);
        } else {
          home = Column(
            children: [
              IncomingCallBanner(state: state),
              Expanded(child: HomeScreen(state: state)),
            ],
          );
        }
        return MaterialApp(
          title: 'ARK8',
          debugShowCheckedModeBanner: false,
          theme: Ark8Theme.dark(),
          home: home,
        );
      },
    );
  }
}
