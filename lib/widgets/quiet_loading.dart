import 'package:flutter/material.dart';

/// A loading circle that only appears when loading takes a while. Most screens
/// are ready within a few frames, and a circle for that moment is a flash.
class QuietLoading extends StatefulWidget {
  const QuietLoading({super.key});
  @override
  State<QuietLoading> createState() => _QuietLoadingState();
}

class _QuietLoadingState extends State<QuietLoading>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      animationBehavior: AnimationBehavior.preserve)
    ..forward();
  late final _opacity =
      CurvedAnimation(parent: _time, curve: const Interval(.6, 1));

  @override
  void dispose() {
    _opacity.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
      child: FadeTransition(
          opacity: _opacity, child: const CircularProgressIndicator()));
}
