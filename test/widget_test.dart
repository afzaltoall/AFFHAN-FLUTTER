// Widget tests for the AFFHAN app.
//
// These replace the generated counter test, which referenced a MyApp class
// that no longer exists and so broke `flutter analyze` outright.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:affhan_app/main.dart';
import 'package:affhan_app/screens/home_screen.dart';
import 'package:affhan_app/widgets/product_card.dart';

void main() {
  testWidgets('splash shows the logo, then hands over to the home screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AffhanApp());

    // Splash first: the mark, and no home content yet.
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);

    // Past the minimum visible window and the transition.
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('home screen carries the hero copy and the catalogue grid',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump();

    expect(find.text('from one trusted partner'), findsOneWidget);
    expect(find.text('GLOBAL B2B SOURCING MARKETPLACE'), findsOneWidget);
    expect(find.text('Explore the Latest Global Inventory'), findsOneWidget);
    expect(find.text('What are you sourcing today?'), findsOneWidget);
    expect(find.byType(ProductCard), findsWidgets);
  });

  testWidgets('no product card offers a price or a cart',
      (WidgetTester tester) async {
    // The business model is inquiry-only. This guards the rule at the UI
    // layer: if a price or a basket ever appears on a card, this fails.
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump();

    expect(find.textContaining(RegExp(r'[$₹€£]\s*\d')), findsNothing);
    expect(find.byIcon(Icons.shopping_cart), findsNothing);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsNothing);
    expect(find.byIcon(Icons.add_shopping_cart), findsNothing);
    expect(find.text('Inquire Now'), findsWidgets);
  });
}
