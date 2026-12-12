import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/auth_controller.dart';

/// Alias preserved for compatibility with default widget test scaffolding.
typedef MyApp = SpeedExpApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final savedSession = await AuthController.loadSavedSession();
  runApp(SpeedExpApp(initialSession: savedSession));
}
