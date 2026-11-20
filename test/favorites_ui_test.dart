import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_app.dart';
import 'helpers/test_fonts.dart';

import 'package:beauty_salons/core/data/app_dependencies.dart';
import 'package:beauty_salons/core/data/app_scope.dart';
import 'package:beauty_salons/core/data/mock/mock_network.dart';
import 'package:beauty_salons/core/services/app_state_service.dart';
import 'package:beauty_salons/features/favorites/favorites_screen.dart';

/// Экран «Избранное»: сердечко убирает салон сразу; при ошибке сети салон возвращается и появляется сообщение.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadTestFonts);

  setUp(() => AppStateService().resetSession());
  tearDown(() => AppStateService().resetSession());

  testWidgets('сбой сети при удалении из избранного: салон остаётся, сообщение «Не удалось обновить избранное»', (tester) async {
    useBigPhone(tester);
    final net = MockNetwork();
    final deps = AppDependencies.mock(network: net);
    await tester.pumpWidget(
      AppScope(
        dependencies: deps,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: FavoritesScreen(onBack: () {}, onSalonTap: (_) {}, onMasterTap: (_) {}, onBookSalon: (_) {}),
        ),
      ),
    );
    await settle(tester);
    final before = deps.appState.favoriteSalonIds;
    expect(before, isNotEmpty);

    net.failNext();
    await tester.tap(find.byIcon(Icons.favorite).first);
    await settle(tester);

    expect(deps.appState.favoriteSalonIds, before, reason: 'после сбоя откат');
    expect(find.text('Не удалось обновить избранное'), findsOneWidget);
    await disposeTree(tester);
  });

  testWidgets('без сбоя салон убирается из списка', (tester) async {
    useBigPhone(tester);
    final deps = AppDependencies.mock(network: MockNetwork());
    await tester.pumpWidget(
      AppScope(
        dependencies: deps,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: FavoritesScreen(onBack: () {}, onSalonTap: (_) {}, onMasterTap: (_) {}, onBookSalon: (_) {}),
        ),
      ),
    );
    await settle(tester);
    final before = deps.appState.favoriteSalonIds;
    await tester.tap(find.byIcon(Icons.favorite).first);
    await settle(tester);
    expect(deps.appState.favoriteSalonIds.length, before.length - 1);
    expect(find.text('Не удалось обновить избранное'), findsNothing);
    await disposeTree(tester);
  });
}
