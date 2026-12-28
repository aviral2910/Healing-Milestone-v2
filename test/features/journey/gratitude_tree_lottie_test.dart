import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/gratitude_tree.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/tree_history_strip.dart';
import 'package:lottie/lottie.dart';

void main() {
  test('gratitude_tree.json parses cleanly with LottieComposition', () async {
    final file = File('assets/animations/gratitude_tree.json');
    expect(file.existsSync(), isTrue);

    final bytes = await file.readAsBytes();
    final composition = await LottieComposition.fromBytes(bytes);

    expect(composition.durationFrames, closeTo(240.0, 0.1));
    expect(composition.frameRate, closeTo(30.0, 0.1));
    expect(composition.warnings, isEmpty);

    // Verify layer names targeted by per-layer organic drying ValueDelegates exist in Lottie
    final layerNames = composition.layers.map((l) => l.name).toSet();
    expect(layerNames, contains('AmbientCrownAura'));
    expect(layerNames, contains('GroundBase'));
    expect(layerNames, contains('ForegroundGrass'));
    expect(layerNames, contains('SaplingLeafLeft'));
    expect(layerNames, contains('SaplingLeafRight'));
    expect(layerNames, contains('MidCrownCenter'));
    expect(layerNames, contains('SunTuft1'));
    expect(layerNames, contains('YoungTop'));
    for (int i = 0; i < 11; i++) {
      expect(layerNames, contains('Blossom_$i'));
    }
    for (int i = 0; i < 7; i++) {
      expect(layerNames, contains('LightMote_$i'));
      expect(layerNames, contains('RimLeaf_$i'));
    }
  });

  test('GratitudeTreeStage maps score buckets to clean milestone frames', () {
    expect(GratitudeTreeStage.fromScore(0), GratitudeTreeStage.seed);
    expect(GratitudeTreeStage.fromScore(19), GratitudeTreeStage.seed);
    expect(GratitudeTreeStage.fromScore(20), GratitudeTreeStage.sapling);
    expect(GratitudeTreeStage.fromScore(45), GratitudeTreeStage.youngTree);
    expect(GratitudeTreeStage.fromScore(65), GratitudeTreeStage.lushTree);
    expect(GratitudeTreeStage.fromScore(85), GratitudeTreeStage.blossoming);
    expect(GratitudeTreeStage.fromScore(95), GratitudeTreeStage.fullBloom);
    expect(GratitudeTreeStage.fromScore(100), GratitudeTreeStage.fullBloom);
  });

  testWidgets('GratitudeTree transitions smoothly across stages, drying, and watering revival', (
    tester,
  ) async {
    int score = 25;
    int replay = 0;
    int water = 0;
    TreeHydration hydration = TreeHydration.fresh;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            return Scaffold(
              backgroundColor: Colors.black,
              body: Column(
                children: [
                  GratitudeTree(
                    gratitudeScore: score,
                    hydration: hydration,
                    replayTrigger: replay,
                    waterTrigger: water,
                  ),
                  TextButton(
                    onPressed: () => setState(() => score = 75),
                    child: const Text('Grow Lush'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => hydration = TreeHydration.thirsty),
                    child: const Text('Thirsty'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => hydration = TreeHydration.dry),
                    child: const Text('Dry'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      hydration = TreeHydration.fresh;
                      score = 100;
                      water++;
                    }),
                    child: const Text('Water Revive'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => replay++),
                    child: const Text('Replay'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    await tester.tap(find.text('Grow Lush'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));

    await tester.tap(find.text('Thirsty'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    await tester.tap(find.text('Dry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pump(const Duration(milliseconds: 900));

    await tester.tap(find.text('Water Revive'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 1800));

    await tester.tap(find.text('Replay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.byType(Lottie), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Client-side 90-day history computes missed Fresh, Thirsty, and Dry decay accurately', () {
    final items = buildTreeHistoryFromWateredEvents(
      wateredDays: const [
        WateredDayEvent(wateredDate: '2026-12-19', gratitudeScore: 55),
        WateredDayEvent(wateredDate: '2026-12-25', gratitudeScore: 60),
      ],
      todayScore: 70,
      todayHydration: TreeHydration.fresh,
      todayWatered: true,
      days: 90,
      now: DateTime(2026, 12, 27),
    );
    expect(items.length, 90);
    final byDate = {for (final i in items) i.isoDate: i};

    // Pre-join days
    expect(byDate['2026-12-18']!.hasData, isFalse);
    // Watered day
    expect(byDate['2026-12-19']!.watered, isTrue);
    expect(byDate['2026-12-19']!.score, 55);
    // Missed 1 day -> fresh, no drop
    expect(byDate['2026-12-20']!.hydration, TreeHydration.fresh);
    expect(byDate['2026-12-20']!.watered, isFalse);
    expect(byDate['2026-12-20']!.score, 55);
    // Missed 2-3 days -> thirsty, grace (no decay)
    expect(byDate['2026-12-21']!.hydration, TreeHydration.thirsty);
    expect(byDate['2026-12-22']!.hydration, TreeHydration.thirsty);
    expect(byDate['2026-12-22']!.score, 55);
    // Missed 4-5 days -> dry (-5/day)
    expect(byDate['2026-12-23']!.hydration, TreeHydration.dry);
    expect(byDate['2026-12-23']!.score, 50);
    expect(byDate['2026-12-24']!.hydration, TreeHydration.dry);
    expect(byDate['2026-12-24']!.score, 45);
    // Revived Dec 25
    expect(byDate['2026-12-25']!.hydration, TreeHydration.fresh);
    expect(byDate['2026-12-25']!.watered, isTrue);
    expect(byDate['2026-12-25']!.score, 60);
    // Today Dec 27
    expect(byDate['2026-12-27']!.isToday, isTrue);
    expect(byDate['2026-12-27']!.score, 70);
  });

  testWidgets('TreeHistoryStrip renders 90-day UAT timeline and triggers selection on tap', (
    tester,
  ) async {
    final items = buildUatDemoTreeHistory(
      todayScore: 100,
      todayHydration: TreeHydration.fresh,
      todayWatered: true,
      now: DateTime(2026, 12, 27),
    );
    expect(items.length, 90);
    expect(items.last.isToday, isTrue);

    TreeDaySnapshot? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: TreeHistoryStrip(
              items: items,
              selectedIsoDate: items.last.isoDate,
              onSelectDay: (d) => tapped = d,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    // Tap yesterday (Dec 26)
    await tester.tap(find.text('26'));
    await tester.pump();
    expect(tapped, isNotNull);
    expect(tapped!.date.day, 26);
    expect(tester.takeException(), isNull);
  });
}
