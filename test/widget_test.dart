import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:speed_exp/app.dart';
import 'package:speed_exp/features/auth/login_screen.dart';
import 'package:speed_exp/widgets/loading_view.dart';

void main() {
  testWidgets('Opening /login without a session shows the login form',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.defaultRouteNameTestValue = '/login';
    addTearDown(dispatcher.clearDefaultRouteNameTestValue);

    await tester.pumpWidget(const SpeedExpApp());
    final localizationWarning = tester.takeException();
    if (localizationWarning != null) {
      expect(localizationWarning.toString(),
          contains("This application's locale, ar, is not supported"));
    }
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(LoadingView), findsNothing);
  });
}
