import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/services/pip_overlay_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// Observe the same GetX/RouteAware timing as VideoDetailPageV. In didPushNext,
// the destination already is Get.currentRoute, while the new page has not yet
// initialized. A page count cannot identify the incoming playback page here.
class _VideoRouteProbe extends StatefulWidget {
  const _VideoRouteProbe(this.onPushNext);

  final void Function(String destination, bool allowsPip) onPushNext;

  @override
  State<_VideoRouteProbe> createState() => _VideoRouteProbeState();
}

class _VideoRouteProbeState extends State<_VideoRouteProbe>
    with RouteAware, RouteAwareMixin {
  @override
  void didPushNext() {
    super.didPushNext();
    widget.onPushNext(
      Get.currentRoute,
      PipOverlayService.canStartPipOnPush(Get.currentRoute),
    );
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('video'));
}

void main() {
  tearDown(Get.reset);

  testWidgets('A to recommended B leaves A ready for a later PiP return', (
    tester,
  ) async {
    final decisions = <({String destination, bool allowsPip})>[];
    await tester.pumpWidget(
      GetMaterialApp(
        defaultTransition: Transition.noTransition,
        navigatorObservers: [routeObserver],
        getPages: [
          GetPage(
            name: '/',
            page: () => const Scaffold(body: Text('home')),
          ),
          GetPage(
            name: '/videoV',
            page: () => _VideoRouteProbe((destination, allowsPip) {
              decisions.add((destination: destination, allowsPip: allowsPip));
            }),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    Get.toNamed<void>('/videoV', arguments: 'A', preventDuplicates: false);
    await tester.pumpAndSettle();
    Get.toNamed<void>('/videoV', arguments: 'B', preventDuplicates: false);
    await tester.pumpAndSettle();
    expect(
      decisions,
      [(destination: '/videoV', allowsPip: false)],
      reason:
          'B must not close an automatically created A overlay as a user stop.',
    );

    Get.back<void>();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/videoV');
    expect(Get.arguments, 'A');
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
    expect(tester.takeException(), isNull);
  });

  for (final destination in ['/videoV', '/liveRoom', '/audio']) {
    test('pushing $destination transfers playback without a temporary PiP', () {
      expect(PipOverlayService.canStartPipOnPush(destination), isFalse);
    });
  }

  for (final destination in ['/member', '/search']) {
    test('pushing $destination still allows the video to continue in PiP', () {
      expect(PipOverlayService.canStartPipOnPush(destination), isTrue);
    });
  }
}
