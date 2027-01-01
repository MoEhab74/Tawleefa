import 'package:flutter/material.dart';

/// Synchronizes the recipe details body and bottom bar with the route's Hero
/// transition: glides upward & fades in on open, glides downward & fades out on pop.
class RecipeChoreographedEntrance extends StatelessWidget {
  const RecipeChoreographedEntrance({
    super.key,
    required this.animation,
    required this.beginOffset,
    required this.fadeInterval,
    required this.slideInterval,
    required this.child,
  });

  final Animation<double> animation;
  final Offset beginOffset;
  final Interval fadeInterval;
  final Interval slideInterval;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final slideCurve = CurvedAnimation(
      parent: animation,
      curve: Interval(
        slideInterval.begin,
        slideInterval.end,
        curve: Curves.easeOutCubic,
      ),
      reverseCurve: Interval(
        slideInterval.begin,
        slideInterval.end,
        curve: Curves.easeInCubic,
      ),
    );
    final fadeCurve = CurvedAnimation(
      parent: animation,
      curve: Interval(
        fadeInterval.begin,
        fadeInterval.end,
        curve: Curves.easeOut,
      ),
      reverseCurve: Interval(
        fadeInterval.begin,
        fadeInterval.end,
        curve: Curves.easeIn,
      ),
    );

    return FadeTransition(
      opacity: fadeCurve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: beginOffset,
          end: Offset.zero,
        ).animate(slideCurve),
        child: child,
      ),
    );
  }
}
