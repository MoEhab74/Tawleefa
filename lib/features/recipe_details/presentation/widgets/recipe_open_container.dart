import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/services/get_it_service.dart';
import 'package:tadbirrah/core/widgets/app_recipe_image.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/recipe_details/presentation/manager/cubit/recipe_details_cubit.dart';
import 'package:tadbirrah/features/recipe_details/presentation/views/recipe_details_view.dart';

/// Photo-only Hero wrapper that morphs ONLY the recipe image (with smoothly
/// interpolated rounded corners) between recipe cards and [RecipeDetailsView],
/// avoiding whole-card stretch or fadeThrough blink artifacts.
class RecipeHeroImage extends StatelessWidget {
  const RecipeHeroImage({
    super.key,
    required this.imageUrl,
    this.heroTag,
    this.borderRadius = BorderRadius.zero,
    this.fit = BoxFit.cover,
  });

  final String? imageUrl;
  final String? heroTag;
  final BorderRadius borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final image = AppRecipeImage(imageUrl: imageUrl, fit: fit);
    if (heroTag == null) return image;

    return Hero(
      tag: heroTag!,
      createRectTween: (begin, end) =>
          MaterialRectCenterArcTween(begin: begin, end: end),
      flightShuttleBuilder: (
        flightContext,
        animation,
        flightDirection,
        fromHeroContext,
        toHeroContext,
      ) {
        final fromRadius =
            (fromHeroContext.widget as Hero).child is _HeroClippedImage
                ? ((fromHeroContext.widget as Hero).child as _HeroClippedImage)
                    .borderRadius
                : borderRadius;
        final toRadius =
            (toHeroContext.widget as Hero).child is _HeroClippedImage
                ? ((toHeroContext.widget as Hero).child as _HeroClippedImage)
                    .borderRadius
                : BorderRadius.circular(24.r);

        return AnimatedBuilder(
          animation: animation,
          builder: (_, child) {
            final rawT = flightDirection == HeroFlightDirection.push
                ? animation.value
                : 1.0 - animation.value;
            final currentRadius = BorderRadius.lerp(
                  fromRadius,
                  toRadius,
                  Curves.easeInOutCubic.transform(rawT.clamp(0.0, 1.0)),
                ) ??
                toRadius;
            return ClipRRect(
              borderRadius: currentRadius,
              child: child,
            );
          },
          child: AppRecipeImage(
            imageUrl: imageUrl,
            fit: fit,
            fadeInDuration: Duration.zero,
          ),
        );
      },
      child: _HeroClippedImage(
        borderRadius: borderRadius,
        child: image,
      ),
    );
  }
}

class _HeroClippedImage extends StatelessWidget {
  const _HeroClippedImage({
    required this.borderRadius,
    required this.child,
  });

  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (borderRadius == BorderRadius.zero) return child;
    return ClipRRect(
      borderRadius: borderRadius,
      child: child,
    );
  }
}

/// Navigates smoothly from a recipe card into [RecipeDetailsView] using a
/// clean cross-fade route while [RecipeHeroImage] flies ONLY the recipe photo.
class RecipeOpenContainer extends StatelessWidget {
  final RecipeModel recipe;
  final bool? initialIsFavorite;
  final bool showSidePairings;
  final MealType? mealType;
  final String? heroTag;
  final Widget Function(VoidCallback openContainer) closedBuilder;

  const RecipeOpenContainer({
    super.key,
    required this.recipe,
    this.initialIsFavorite,
    this.showSidePairings = true,
    this.mealType,
    this.heroTag,
    required this.closedBuilder,
  });

  void _openDetails(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 360),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, __, ___) => BlocProvider(
          create: (_) => getIt<RecipeDetailsCubit>()
            ..loadRecipe(
              recipe,
              initialIsFavorite: initialIsFavorite,
              showSidePairings: showSidePairings,
              mealType: mealType,
            ),
          child: RecipeDetailsView(heroTag: heroTag),
        ),
        transitionsBuilder: (_, animation, __, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return closedBuilder(() => _openDetails(context));
  }
}
