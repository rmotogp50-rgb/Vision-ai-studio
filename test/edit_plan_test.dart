import 'package:flutter_test/flutter_test.dart';
import 'package:vision_ai_studio/edit_plan.dart';

void main() {
  test('jeda di tengah dipotong', () {
    final k = keepFromSilence('silence_start: 2\nsilence_end: 5 |', 8);
    expect(k.length, 2);
    expect(k.first.end, closeTo(2.12, 0.001));
    expect(k.last.start, closeTo(4.88, 0.001));
  });
  test('split membagi satu segmen', () {
    expect(splitAt(const [Segment(0, 4)], 2).length, 2);
  });
}
