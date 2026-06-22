import 'package:chatbill/presentation/widgets/liquid_glass_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('moves the selection lens for every tab transition', (
    tester,
  ) async {
    var currentIndex = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  const Positioned.fill(child: ColoredBox(color: Colors.white)),
                  // Mirrors MainShell's conditional add/mic FAB siblings.
                  if (currentIndex == 0 || currentIndex == 2)
                    const Positioned(
                      right: 16,
                      bottom: 96,
                      child: SizedBox(width: 56, height: 56),
                    ),
                  Positioned(
                    key: const ValueKey('main-liquid-glass-navigation'),
                    left: 16,
                    right: 16,
                    bottom: 16,
                    height: 64,
                    child: LiquidGlassNavigationBar(
                      currentIndex: currentIndex,
                      selectedColor: Colors.blue,
                      onTap: (index) => setState(() => currentIndex = index),
                      items: const [
                        LiquidGlassNavigationItem(
                          icon: Icons.today_outlined,
                          selectedIcon: Icons.today,
                          label: 'Today',
                        ),
                        LiquidGlassNavigationItem(
                          icon: Icons.bar_chart_outlined,
                          selectedIcon: Icons.bar_chart,
                          label: 'Stats',
                        ),
                        LiquidGlassNavigationItem(
                          icon: Icons.book_outlined,
                          selectedIcon: Icons.book,
                          label: 'Journal',
                        ),
                        LiquidGlassNavigationItem(
                          icon: Icons.person_outline,
                          selectedIcon: Icons.person,
                          label: 'Profile',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    expect(find.byIcon(Icons.today), findsOneWidget);
    expect(find.byIcon(Icons.bar_chart_outlined), findsOneWidget);

    Future<void> expectLensMovesTo(String label, int index) async {
      final lens = find.byKey(const ValueKey('liquid-glass-selection-lens'));
      final startX = tester.getTopLeft(lens).dx;

      await tester.tap(find.bySemanticsLabel(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final movingX = tester.getTopLeft(lens).dx;
      expect(movingX, isNot(closeTo(startX, 0.5)));

      await tester.pumpAndSettle();
      expect(currentIndex, index);
    }

    await expectLensMovesTo('Stats', 1);
    await expectLensMovesTo('Journal', 2);
    await expectLensMovesTo('Profile', 3);
    await expectLensMovesTo('Today', 0);

    final lens = find.byKey(const ValueKey('liquid-glass-selection-lens'));
    final bar = find.byType(LiquidGlassNavigationBar);
    final idleLensHeight = tester.getSize(lens).height;
    final startCenter = tester.getCenter(lens);
    final itemWidth = tester.getSize(bar).width / 4;
    final gesture = await tester.startGesture(startCenter);

    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await gesture.moveBy(Offset(itemWidth * 3 - 20, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(
      currentIndex,
      0,
      reason: 'Pages switch only after the drag settles.',
    );
    expect(tester.getCenter(lens).dx, greaterThan(startCenter.dx));
    expect(tester.getSize(lens).height, greaterThan(idleLensHeight));
    expect(find.byIcon(Icons.person), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(currentIndex, 3);
  });
}
