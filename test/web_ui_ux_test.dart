import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speed_exp/core/core.dart';
import 'package:speed_exp/models/models.dart';
import 'package:speed_exp/widgets/widgets.dart';

void main() {
  List<AppDestination> buildAll14Destinations() {
    const idsAndLabels = [
      ('daily_journal', 'اليومية'),
      ('vouchers', 'السندات'),
      ('custody', 'العهدة النقدية'),
      ('projects', 'المشاريع'),
      ('contractors', 'المقاولون'),
      ('extracts', 'المستخلصات'),
      ('disbursement_orders', 'أوامر الصرف'),
      ('orders', 'الطلبات'),
      ('banks', 'الحسابات البنكية'),
      ('cheques', 'الشيكات'),
      ('project_pnl', 'ربح وخسارة المشروع'),
      ('executive_overview', 'ملخص الإدارة'),
      ('audit_log', 'سجل الرقابة'),
      ('settings', 'الإعدادات'),
    ];
    return [
      for (final (id, label) in idsAndLabels)
        AppDestination(
          id: id,
          label: label,
          icon: Icons.circle_outlined,
          selectedIcon: Icons.circle,
          builder: (_) => Center(child: Text('محتوى $label')),
        ),
    ];
  }

  const adminUser = UserModel(
    id: 1,
    fullName: 'حازم أحمد',
    loginName: 'admin',
    role: 'admin',
    isActive: true,
  );

  const companies = [
    CompanySummary(
      id: 1,
      code: 'holding',
      name: 'القابضة',
      legalName: 'شركة البنيان القابضة',
      isDefault: true,
    ),
    CompanySummary(
      id: 2,
      code: 'advanced',
      name: 'المتقدمة',
      legalName: 'شركة البنيان المتقدمة للمقاولات',
    ),
  ];

  testWidgets(
    'AppShell renders grouped scrollable sidebar on Desktop 1366x768 without overflow, Drawer on Tablet 820x1024, and NotchedNavBar on Mobile 390x844',
    (tester) async {
      final destinations = buildAll14Destinations();

      // 1. Desktop laptop resolution (1366x768 with all 14 items -> zero overflow!)
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(advanced: true),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: AppShell(
            destinations: destinations,
            selectedIndex: 1,
            onSelect: (_) {},
            currentUser: adminUser,
            onLogout: () {},
            companies: companies,
            selectedCompanyId: 2,
            onCompanyChanged: (_) {},
            pendingOfflineCount: 2,
            onQuickNewVoucher: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimatedNotchedNavBar), findsNothing);
      expect(find.text('نظرة عامة'), findsOneWidget);
      expect(find.text('العمليات المالية'), findsOneWidget);
      expect(find.text('المشاريع والأطراف'), findsOneWidget);

      // 2. Tablet resolution (820x1024 -> collapsible Drawer, no bottom nav)
      tester.view.physicalSize = const Size(820, 1024);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AnimatedNotchedNavBar), findsNothing);
      expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();
      expect(find.text('العمليات المالية'), findsOneWidget);
      Navigator.of(tester.element(find.byType(Scaffold))).pop();
      await tester.pumpAndSettle();

      // 3. Mobile resolution (390x844 -> keeps AnimatedNotchedNavBar with company theme color)
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final navBar = tester.widget<AnimatedNotchedNavBar>(
        find.byType(AnimatedNotchedNavBar),
      );
      expect(navBar.activeColor, const Color(0xFF0F766E));
    },
  );

  testWidgets(
    'AppTheme, ActiveCompanyBanner, WebDataTableScroll, KeyboardDialogScope, and AppErrorMessages enforce Web UX contracts',
    (tester) async {
      final advTheme = AppTheme.light(advanced: true);
      expect(advTheme.colorScheme.primary, const Color(0xFF0F766E));

      var submitted = 0;
      var cancelled = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: advTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: KeyboardDialogScope(
                onSubmit: () => submitted++,
                onCancel: () => cancelled++,
                child: Column(
                  children: [
                    ActiveCompanyBanner(company: companies[1]),
                    const TextField(autofocus: true),
                    Expanded(
                      child: WebDataTableScroll(
                        minWidth: 900,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('رقم السند')),
                            DataColumn(label: Text('المبلغ')),
                          ],
                          rows: const [
                            DataRow(
                              cells: [
                                DataCell(Text('00-1001')),
                                DataCell(Text('95,000.00 ر.س')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('شركة البنيان المتقدمة للمقاولات'),
        findsOneWidget,
      );
      expect(find.byType(Scrollbar), findsWidgets);
      expect(find.byType(SelectionArea), findsOneWidget);

      // Ctrl + S triggers onSubmit
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(submitted, 1);

      // Escape triggers onCancel
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(cancelled, 1);

      // Raw technical error never leaks
      final friendly = AppErrorMessages.friendly(
        Exception('SocketException: Connection refused 127.0.0.1:3000'),
        fallback: 'تعذر تحميل البيانات.',
      );
      expect(friendly, 'تعذر تحميل البيانات.');
      expect(friendly.contains('SocketException'), isFalse);
    },
  );
}
