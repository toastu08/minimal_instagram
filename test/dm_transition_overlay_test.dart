// Tests for the inbox <-> conversation transition overlay.
//
// The overlay is Flutter-only and sits on top of the WebView, so it is tested in
// isolation. The geometry lives in pure static helpers, asserted directly; the
// widget tests confirm the idle state renders nothing, forward shows the
// conversation skeleton, back shows the inbox skeleton, everything is
// pointer-transparent, and the expensive per-frame effects stay out.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_instagram/navigation/dm_transition.dart';
import 'package:minimal_instagram/ui/common/dm_transition_overlay.dart';
import 'package:minimal_instagram/ui/common/loading_skeleton.dart';

void main() {
  test('forward skeleton slides in from the right and exits left', () {
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0), 1);
    // Mid-slide is strictly between the edges.
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.16),
      greaterThan(0),
    );
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.16),
      lessThan(1),
    );
    // Settles to 0 at the end of the slide-in and stays there through the hold.
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.32), 0);
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.5), 0);
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.75), 0);
    // The exit is a slide to the left, not a fade.
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.875),
      lessThan(0),
    );
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 0.875),
      greaterThan(-1),
    );
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, 1), -1);
  });

  test('back skeleton slides in from the left and exits right', () {
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0), -1);
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.16),
      lessThan(0),
    );
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.16),
      greaterThan(-1),
    );
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.32), 0);
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.5), 0);
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.75), 0);
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.875),
      greaterThan(0),
    );
    expect(
      DmTransitionOverlay.skeletonSlideX(DmTransition.back, 0.875),
      lessThan(1),
    );
    expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, 1), 1);
  });

  test('skeleton rests at zero through the hold', () {
    for (final double p in <double>[0.32, 0.5, 0.75]) {
      expect(DmTransitionOverlay.skeletonSlideX(DmTransition.forward, p), 0);
      expect(DmTransitionOverlay.skeletonSlideX(DmTransition.back, p), 0);
    }
  });

  Future<void> pumpOverlay(
    WidgetTester tester, {
    required DmTransition direction,
    required double value,
  }) {
    final AnimationController controller = AnimationController(
      vsync: const TestVSync(),
      value: value,
    );
    addTearDown(controller.dispose);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              const SizedBox.expand(child: Text('page')),
              DmTransitionOverlay(animation: controller, direction: direction),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('idle renders nothing and does not obscure the page', (
    WidgetTester tester,
  ) async {
    await pumpOverlay(tester, direction: DmTransition.none, value: 1);

    expect(find.text('page'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DmTransitionOverlay),
        matching: find.byType(FractionalTranslation),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'forward shows the conversation skeleton and is pointer-transparent',
    (WidgetTester tester) async {
      await pumpOverlay(tester, direction: DmTransition.forward, value: 0.5);

      expect(find.byType(ConversationSkeleton), findsOneWidget);
      expect(find.byType(InboxSkeleton), findsNothing);
      // The shimmer, its full-screen ShaderMask and the fade were removed on
      // purpose: they repainted or saveLayered the whole screen over the
      // platform view.
      expect(
        find.descendant(
          of: find.byType(DmTransitionOverlay),
          matching: find.byType(ShaderMask),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DmTransitionOverlay),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DmTransitionOverlay),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      expect(
        tester
            .widget<IgnorePointer>(
              find.byKey(DmTransitionOverlay.ignorePointerKey),
            )
            .ignoring,
        isTrue,
      );
    },
  );

  testWidgets('back shows the inbox skeleton and is pointer-transparent', (
    WidgetTester tester,
  ) async {
    await pumpOverlay(tester, direction: DmTransition.back, value: 0.5);

    expect(find.byType(InboxSkeleton), findsOneWidget);
    expect(find.byType(ConversationSkeleton), findsNothing);
    expect(
      find.descendant(
        of: find.byType(DmTransitionOverlay),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );
    expect(
      tester
          .widget<IgnorePointer>(
            find.byKey(DmTransitionOverlay.ignorePointerKey),
          )
          .ignoring,
      isTrue,
    );
  });
}
