import 'dart:math' as math;

/// How much free height, in PDF points, is shared between the lines of a page.
///
/// Letters and line widths never change: the lines only move apart. The same
/// rule is written in MushafLineSpread.swift and MushafPageRenderer.kt.
double mushafSpread(
        {required int cuts, required double height, required double canvas}) =>
    math.max(0, math.min(height - canvas - 8, cuts * 10.0));
