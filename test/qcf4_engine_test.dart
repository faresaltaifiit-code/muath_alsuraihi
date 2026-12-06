import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/qcf4_engine.dart';

class FakeRuntime implements Qcf4Runtime {
  int initializes = 0;
  bool fail = false;
  int? missingPage;
  final List<int> fonts = [];

  @override
  Future<void> initialize() async {
    initializes++;
    if (fail) throw StateError('unavailable');
  }

  @override
  Future<void> prepareFont(int page) async => fonts.add(page);

  @override
  bool hasPageData(int page) => page != missingPage;
}

void main() {
  test('preview bounds and neighbor windows never expose other pages', () {
    expect(Qcf4PreviewEngine.windowFor(1), [1, 2]);
    expect(Qcf4PreviewEngine.windowFor(3), [3, 2, 4]);
    expect(Qcf4PreviewEngine.windowFor(4), [4, 3]);
    expect(() => Qcf4PreviewEngine.windowFor(0), throwsRangeError);
    expect(() => Qcf4PreviewEngine.windowFor(5), throwsRangeError);
  });

  test('prepares current page and neighbors after one initialization', () async {
    final runtime = FakeRuntime();
    final engine = Qcf4PreviewEngine(runtime: runtime);
    await engine.prepareWindow(3);
    await engine.prepareWindow(4);
    expect(runtime.initializes, 1);
    expect(runtime.fonts, [3, 2, 4, 4, 3]);
  });

  test('missing data fails and initialization can be retried', () async {
    final runtime = FakeRuntime()..missingPage = 4;
    final engine = Qcf4PreviewEngine(runtime: runtime);
    await expectLater(engine.initialize(), throwsStateError);
    runtime.missingPage = null;
    await engine.initialize();
    expect(runtime.initializes, 2);
  });
}
