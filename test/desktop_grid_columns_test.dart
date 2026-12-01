import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/rcmd/controller.dart';

void main() {
  test('desktop grid respects preference and eight-column cap', () {
    expect(RcmdController.resolveDesktopColumns(4, 1600), 4);
    expect(RcmdController.resolveDesktopColumns(99, 5000), 8);
    expect(RcmdController.resolveDesktopColumns(-2, 1600), 1);
  });

  test('desktop grid keeps cards at least 220 logical pixels wide', () {
    for (final width in [220.0, 449.0, 450.0, 900.0, 1100.0, 1920.0]) {
      final columns = RcmdController.resolveDesktopColumns(8, width);
      expect((width - (columns - 1) * 10) / columns, greaterThanOrEqualTo(220));
    }
    expect(RcmdController.resolveDesktopColumns(8, 100), 1);
    expect(RcmdController.resolveDesktopColumns(8, 0), 1);
  });

  test('larger fonts reduce capacity and resizing restores preference', () {
    expect(RcmdController.resolveDesktopColumns(4, 1000, textScale: 2), 2);
    expect(RcmdController.resolveDesktopColumns(4, 500), 2);
    expect(RcmdController.resolveDesktopColumns(4, 1000), 4);
  });
}
