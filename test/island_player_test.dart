import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/widgets/island_player.dart';

void main() {
  testWidgets('with no song the island player has nothing to open into', (tester) async {
    final c = PlayerController();
    late BuildContext ctx;
    await tester.pumpWidget(
      PlayerScope(
        controller: c,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold(body: IslandPlayer());
            },
          ),
        ),
      ),
    );
    expect(IslandPlayer.available(ctx), isFalse);
    expect(find.byKey(const ValueKey('island-player')), findsNothing);
  });
}
