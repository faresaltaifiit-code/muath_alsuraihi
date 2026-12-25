import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/widgets/app_design_widgets.dart';

void main() {
  test('the corner star is clear in a tall card and soft in a low one', () {
    expect(CornerStar.strengthAt(130), closeTo(.42, .001));
    expect(CornerStar.strengthAt(100), closeTo(.42, .001));
    expect(CornerStar.strengthAt(66), closeTo(.18, .001));
    expect(CornerStar.strengthAt(0), closeTo(.18, .001));
    expect(CornerStar.strengthAt(86), inExclusiveRange(.18, .42));
  });
}
