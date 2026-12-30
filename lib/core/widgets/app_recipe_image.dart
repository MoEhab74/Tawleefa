import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_shimmer.dart';

/// Bounded disk cache manager so recipe photos never bloat app storage.
/// Mixes in [ImageCacheManager] so [CachedNetworkImage]'s `maxWidthDiskCache`
/// resizes images safely on disk without throwing.
class RecipeImageCacheManager extends CacheManager with ImageCacheManager {
  static const String _key = 'tadbirrah_recipe_images_v1';
  static final RecipeImageCacheManager instance = RecipeImageCacheManager._();

  RecipeImageCacheManager._()
      : super(
          Config(
            _key,
            stalePeriod: const Duration(days: 7),
            maxNrOfCacheObjects: 50,
          ),
        );
}

/// Displays a recipe's Supabase Storage photo with:
/// - Bounded disk cache (max 50 photos, 7-day retention, <= 800px wide).
/// - Bounded RAM decoding via [memCacheWidth] to keep memory usage low.
/// - A warm themed shimmer loading state while downloading from network.
/// - Graceful fallback to `assets/images/meal.jpg` (or [fallback]) when
///   [imageUrl] is empty, missing (404), or fails to load.
class AppRecipeImage extends StatelessWidget {
  const AppRecipeImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.fallback,
    this.memCacheWidth = 720,
    this.fadeInDuration = const Duration(milliseconds: 160),
  });

  final String? imageUrl;
  final BoxFit fit;
  final Widget? fallback;
  final int memCacheWidth;
  final Duration fadeInDuration;

  static const String _defaultAsset = 'assets/images/meal.jpg';

  Widget _buildDefault() {
    return fallback ??
        Image.asset(
          _defaultAsset,
          fit: fit,
          cacheWidth: memCacheWidth,
        );
  }

  Widget _buildLoadingPlaceholder(BuildContext context) {
    final bgColor = context.isDarkMode
        ? const Color(0xFF3B2D28)
        : AppColors.shimmerBase;
    final iconColor = context.isDarkMode
        ? AppColors.textSecondaryDark.withValues(alpha: 0.45)
        : AppColors.textSecondaryLight.withValues(alpha: 0.35);

    return AppShimmer(
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: bgColor,
        alignment: Alignment.center,
        child: Icon(
          Icons.restaurant_rounded,
          size: 32.sp,
          color: iconColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _buildDefault();
    }

    return CachedNetworkImage(
      imageUrl: trimmed,
      cacheManager: RecipeImageCacheManager.instance,
      memCacheWidth: memCacheWidth,
      maxWidthDiskCache: 800,
      fit: fit,
      useOldImageOnUrlChange: true,
      fadeInDuration: fadeInDuration,
      fadeOutDuration: fadeInDuration == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 100),
      placeholder: (ctx, _) => _buildLoadingPlaceholder(ctx),
      errorWidget: (_, __, ___) => _buildDefault(),
    );
  }
}
