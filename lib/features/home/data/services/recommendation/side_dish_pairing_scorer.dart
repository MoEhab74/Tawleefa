import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';

enum _MainDishProfile {
  seafood,
  gulfSpicedRice,
  pastaAndSteak,
  fastWrapsAndCrispy,
  feastGrillTagine,
  traditionalStew,
}

enum _SideRole {
  soup,
  freshSalad,
  dipOrPickle,
  pastryBake,
  warmSide,
}

/// Culinary pairing re-ranker for the "يتقدّم جنبه" (Side Pairings) section.
///
/// Combines each side's existing hybrid pantry/cost score with authentic
/// Egyptian meal-pairing rules, ingredient-clash guards, and strict side-role
/// diversity (so two soups or two identical side types never appear together).
class SideDishPairingScorer {
  const SideDishPairingScorer();

  List<RecommendedRecipeModel> rankAndDiversify({
    required RecipeModel mainRecipe,
    required List<RecommendedRecipeModel> evaluatedSides,
    int maxResults = 3,
  }) {
    if (evaluatedSides.isEmpty || maxResults <= 0) return const [];

    final mainProfile = _detectMainProfile(mainRecipe);
    final mainName = mainRecipe.nameAr;
    final mainHasChicken = _hasPoultry(mainRecipe);
    final mainHasSeafood = mainProfile == _MainDishProfile.seafood;
    final mainHasEggplant = _containsAny(mainName, const ['باذنجان', 'مسقعة']) ||
        _hasIngredientKeyword(mainRecipe, const ['باذنجان']);
    final mainHasLentils = _containsAny(mainName, const ['عدس', 'كشري']) ||
        _hasIngredientKeyword(mainRecipe, const ['عدس']);
    final mainHasPotato = _containsAny(mainName, const ['بطاطس', 'بطاطا']) ||
        _containsAny(mainRecipe.descriptionAr ?? '', const ['بطاطس محمرة', 'بطاطس مقلية']);
    final mainHasBulgur = mainName.contains('برغل');
    final mainHasMushroom = _containsAny(mainName, const ['مشروم', 'ستروجانوف']) ||
        _hasIngredientKeyword(mainRecipe, const ['مشروم']);
    final mainIsSoup = mainName.contains('شوربة');
    final mainIsPastry = _containsAny(
      mainName,
      const ['جلاش', 'رقاق', 'باف باستري', 'كبيبة', 'فطير شرقي'],
    );
    final mainHasOrzo = mainName.contains('لسان عصفور');
    final mainIsHeavyCarb = _containsAny(
      mainName,
      const [
        'مكرونة',
        'فوتوتشيني',
        'لازانيا',
        'بشاميل',
        'نجرسكو',
        'كشري',
        'معمر',
        'ماك',
        'بيتزا',
        'فطير',
        'كريب',
      ],
    );
    final mainIsShawarmaOrShish =
        _containsAny(mainName, const ['شاورما', 'شيش طاووق']);
    final mainIsEgyptianStreet = _containsAny(
      mainName,
      const ['حواوشي', 'فطير شرقي', 'كبدة', 'سجق', 'قوانص', 'مخ بانيه'],
    );
    final mainIsSteakOrSalmon = _containsAny(
      mainName,
      const ['ستيك', 'بيكاتا', 'ستروجانوف', 'بفتيك', 'سلمون', 'فيليه'],
    );

    final scored =
        <({RecommendedRecipeModel item, _SideRole role, double score})>[];

    for (final candidate in evaluatedSides) {
      final side = candidate.recipe;
      if (side.id == mainRecipe.id) continue;

      final sideRole = _detectSideRole(side);
      final sideName = side.nameAr;

      // --- Hard culinary clash exclusions ---
      if (mainIsSoup && sideRole == _SideRole.soup) continue;
      if (mainIsPastry && sideRole == _SideRole.pastryBake) continue;
      if (mainHasOrzo && sideName.contains('لسان عصفور')) continue;
      if (mainHasLentils && sideName.contains('عدس')) continue;
      if (mainHasPotato && sideName.contains('بطاطس')) continue;
      if (mainHasBulgur && sideName.contains('برغل مفلفل')) continue;
      if (mainHasMushroom && sideName.contains('مشروم')) continue;
      if (mainHasEggplant &&
          (_containsAny(sideName, const ['باذنجان', 'بابا غنوج', 'مسقعة']) ||
              _hasIngredientKeyword(side, const ['باذنجان']))) {
        continue;
      }

      if (mainHasSeafood) {
        if (_hasMeatOrPoultry(side) ||
            _containsAny(
              sideName,
              const [
                'جلاش',
                'رقاق',
                'كبيبة',
                'أجنحة',
                'سلامي',
                'عدس',
                'باف باستري',
                'ثومية',
                'تومية',
                'مشروم',
                'دقوس',
                'كول سلو',
                'بصارة',
                'مسقعة',
                'قرنبيط',
                'فتة باذنجان',
                'برغل مفلفل',
              ],
            )) {
          continue;
        }
      }

      if (mainProfile == _MainDishProfile.pastaAndSteak &&
          _containsAny(
            sideName,
            const [
              'باذنجان عروس مخلل',
              'بصارة',
              'مسقعة',
              'قرنبيط',
              'فتة باذنجان',
              'برغل مفلفل',
              'دقوس',
              'ثومية',
              'عدس',
            ],
          )) {
        continue;
      }

      if (mainProfile == _MainDishProfile.traditionalStew &&
          _containsAny(
            sideName,
            const [
              'ثومية',
              'تومية',
              'دقوس',
              'كول سلو',
              'جارليك بريد',
              'عيش بالتوم',
              'مشروم',
            ],
          )) {
        continue;
      }

      if (mainProfile == _MainDishProfile.gulfSpicedRice &&
          _containsAny(
            sideName,
            const [
              'بصارة',
              'مسقعة',
              'قرنبيط',
              'برغل مفلفل',
              'جارليك بريد',
              'عيش بالتوم',
              'مشروم',
            ],
          )) {
        continue;
      }

      if (mainProfile == _MainDishProfile.fastWrapsAndCrispy &&
          _containsAny(
            sideName,
            const ['بصارة', 'مسقعة', 'قرنبيط', 'فتة باذنجان', 'برغل مفلفل', 'عدس'],
          )) {
        continue;
      }

      // --- Culinary compatibility score ---
      double pairingScore = _baseAffinity(
        mainProfile: mainProfile,
        sideRole: sideRole,
        sideName: sideName,
        mainIsHeavyCarb: mainIsHeavyCarb,
        mainIsShawarmaOrShish: mainIsShawarmaOrShish,
        mainIsEgyptianStreet: mainIsEgyptianStreet,
        mainIsSteakOrSalmon: mainIsSteakOrSalmon,
      );

      // Avoid pairing chicken side (e.g., Caesar chicken / BBQ wings / chicken goulash) with chicken main
      if (mainHasChicken && _hasPoultry(side)) {
        pairingScore -= 28.0;
      }

      // Prefer lighter, quicker sides (<= 25 min) that complement rather than compete
      if (side.totalTimeMin <= 20) {
        pairingScore += 10.0;
      } else if (side.totalTimeMin <= 35) {
        pairingScore += 4.0;
      } else if (side.totalTimeMin >= 55) {
        pairingScore -= 8.0;
      }

      // Combine culinary pairing + personalized pantry/cost/rescue hybrid score
      final combined = (candidate.score * 0.55) + pairingScore;
      scored.add((item: candidate, role: sideRole, score: combined));
    }

    if (scored.isEmpty) {
      return evaluatedSides.take(maxResults).toList();
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    // --- Strict Role Diversity Pass: at most 1 item per _SideRole ---
    final selected = <RecommendedRecipeModel>[];
    final usedRoles = <_SideRole>{};
    final usedIds = <String>{};

    for (final entry in scored) {
      if (selected.length >= maxResults) break;
      if (usedRoles.add(entry.role)) {
        selected.add(entry.item);
        usedIds.add(entry.item.recipe.id);
      }
    }

    // Fallback fill only if fewer distinct roles exist than maxResults
    if (selected.length < maxResults) {
      for (final entry in scored) {
        if (selected.length >= maxResults) break;
        if (usedIds.add(entry.item.recipe.id)) {
          selected.add(entry.item);
        }
      }
    }

    return selected;
  }

  double _baseAffinity({
    required _MainDishProfile mainProfile,
    required _SideRole sideRole,
    required String sideName,
    required bool mainIsHeavyCarb,
    required bool mainIsShawarmaOrShish,
    required bool mainIsEgyptianStreet,
    required bool mainIsSteakOrSalmon,
  }) {
    final isLentilSoup = sideName.contains('عدس');
    final isOrzoSoup = sideName.contains('لسان عصفور');
    final isVegSoup = sideName.contains('شوربة خضار');
    final isMushroomSoup = sideName.contains('شوربة مشروم');
    final isTomatoSoup = sideName.contains('شوربة طماطم');
    final isBaladiSalad = sideName.contains('خضراء بلدي');
    final isYogurtSalad = sideName.contains('زبادي');
    final isColeslaw = sideName.contains('كول سلو');
    final isFattoush = sideName.contains('فتوش');
    final isTabbouleh = sideName.contains('تبولة');
    final isGreekSalad = sideName.contains('يوناني');
    final isBeetSalad = sideName.contains('بنجر');
    final isCaesar = sideName.contains('سيزر');
    final isTahini = sideName.contains('سلطة طحينة');
    final isToumia = _containsAny(sideName, const ['ثومية', 'تومية']);
    final isHummus = sideName.contains('حمص بالطحينة');
    final isBabaGhanoush = sideName.contains('بابا غنوج');
    final isPickledEggplant = sideName.contains('باذنجان عروس مخلل');
    final isPickledTomato = sideName.contains('طماطم متخللة');
    final isDakos = sideName.contains('دقوس');
    final isGarlicBread =
        _containsAny(sideName, const ['جارليك بريد', 'عيش بالتوم']);
    final isCheeseRolls = sideName.contains('أصابع جلاش');
    final isLightPuffPastry = sideName.contains('باف باستري');
    final isPotatoWedges = sideName.contains('ويدجز');
    final isSauteedVeggies = sideName.contains('خضار سوتيه');
    final isWings = sideName.contains('أجنحة');

    switch (mainProfile) {
      case _MainDishProfile.seafood:
        if (isTahini) return 54.0;
        if (isBaladiSalad) return 50.0;
        if (isBabaGhanoush) return 48.0;
        if (isPickledTomato) return 44.0;
        if (isTabbouleh || isBeetSalad) return 42.0;
        if (isSauteedVeggies) return mainIsSteakOrSalmon ? 46.0 : 22.0;
        switch (sideRole) {
          case _SideRole.dipOrPickle:
            return 40.0;
          case _SideRole.freshSalad:
            return isCaesar ? 8.0 : 36.0;
          case _SideRole.warmSide:
            return 14.0;
          case _SideRole.soup:
            return (isOrzoSoup || isVegSoup) ? 14.0 : -26.0;
          case _SideRole.pastryBake:
            return isGarlicBread && mainIsSteakOrSalmon ? 24.0 : -35.0;
        }

      case _MainDishProfile.gulfSpicedRice:
        if (isDakos) return 58.0;
        if (isYogurtSalad) return 56.0;
        if (isBaladiSalad || isFattoush || isTabbouleh) return 44.0;
        if (isTahini || isHummus || isBabaGhanoush) return 38.0;
        if (isCheeseRolls) return 38.0;
        if (isOrzoSoup || isVegSoup) return 34.0;
        switch (sideRole) {
          case _SideRole.dipOrPickle:
            return 34.0;
          case _SideRole.freshSalad:
            return 36.0;
          case _SideRole.soup:
            return isLentilSoup ? -18.0 : 26.0;
          case _SideRole.pastryBake:
            return 22.0;
          case _SideRole.warmSide:
            return 14.0;
        }

      case _MainDishProfile.pastaAndSteak:
        if (isGarlicBread) return 56.0;
        if (isMushroomSoup || isTomatoSoup) return 52.0;
        if (isGreekSalad || isBeetSalad || isCaesar) return 46.0;
        if (isSauteedVeggies) return mainIsSteakOrSalmon ? 52.0 : 30.0;
        if (isPotatoWedges) return mainIsSteakOrSalmon ? 46.0 : 18.0;
        if (isColeslaw) return 32.0;
        if (isFattoush || isBaladiSalad) return 34.0;
        switch (sideRole) {
          case _SideRole.pastryBake:
            return isLightPuffPastry || isCheeseRolls ? 30.0 : -18.0;
          case _SideRole.soup:
            return isLentilSoup ? -28.0 : 28.0;
          case _SideRole.freshSalad:
            return 36.0;
          case _SideRole.warmSide:
            return isWings ? 26.0 : 12.0;
          case _SideRole.dipOrPickle:
            return isTahini || isHummus ? 14.0 : 4.0;
        }

      case _MainDishProfile.fastWrapsAndCrispy:
        if (mainIsShawarmaOrShish) {
          if (isToumia) return 58.0;
          if (isPotatoWedges) return 50.0;
          if (isFattoush || isTabbouleh || isBaladiSalad) return 46.0;
          if (isHummus || isTahini) return 44.0;
          if (isColeslaw) return 38.0;
        } else if (mainIsEgyptianStreet) {
          if (isTahini) return 56.0;
          if (isPickledTomato || isPickledEggplant) return 48.0;
          if (isBaladiSalad) return 48.0;
          if (isPotatoWedges) return 44.0;
          if (isBabaGhanoush) return 42.0;
        } else {
          if (isColeslaw) return 58.0;
          if (isPotatoWedges) return 54.0;
          if (isToumia) return 46.0;
          if (isGarlicBread) return 38.0;
          if (isBaladiSalad || isGreekSalad) return 38.0;
          if (isMushroomSoup || isTomatoSoup) return 32.0;
        }
        switch (sideRole) {
          case _SideRole.freshSalad:
            return 38.0;
          case _SideRole.dipOrPickle:
            return 32.0;
          case _SideRole.warmSide:
            return isWings ? 30.0 : 16.0;
          case _SideRole.pastryBake:
            return isLightPuffPastry || isCheeseRolls ? 28.0 : -14.0;
          case _SideRole.soup:
            return isLentilSoup ? -26.0 : 20.0;
        }

      case _MainDishProfile.feastGrillTagine:
        if (isTahini || isBabaGhanoush || isHummus) return 50.0;
        if (isBaladiSalad || isFattoush || isTabbouleh || isYogurtSalad) {
          return 48.0;
        }
        if (isOrzoSoup || isVegSoup) return 44.0;
        if (isCheeseRolls) return mainIsHeavyCarb ? 18.0 : 42.0;
        if (isPickledEggplant || isPickledTomato) return 40.0;
        if (isSauteedVeggies) return 36.0;
        switch (sideRole) {
          case _SideRole.soup:
            return isLentilSoup ? -16.0 : 34.0;
          case _SideRole.freshSalad:
            return isCaesar ? 20.0 : 36.0;
          case _SideRole.dipOrPickle:
            return 36.0;
          case _SideRole.pastryBake:
            return mainIsHeavyCarb ? -12.0 : 30.0;
          case _SideRole.warmSide:
            return mainIsHeavyCarb ? 10.0 : 20.0;
        }

      case _MainDishProfile.traditionalStew:
        if (isPickledEggplant) return 56.0;
        if (isPickledTomato) return 52.0;
        if (isBaladiSalad) return 50.0;
        if (isOrzoSoup || isVegSoup) return 42.0;
        if (isBabaGhanoush || isTahini) return 38.0;
        if (isYogurtSalad) return 34.0;
        switch (sideRole) {
          case _SideRole.dipOrPickle:
            return 40.0;
          case _SideRole.freshSalad:
            return isCaesar ? 14.0 : 34.0;
          case _SideRole.soup:
            return isLentilSoup ? -8.0 : 28.0;
          case _SideRole.warmSide:
            return 18.0;
          case _SideRole.pastryBake:
            return mainIsHeavyCarb ? -10.0 : 16.0;
        }
    }
  }

  _MainDishProfile _detectMainProfile(RecipeModel recipe) {
    final name = recipe.nameAr;

    if (_containsAny(name, const [
          'سمك',
          'بلطي',
          'بوري',
          'ماكريل',
          'موسى',
          'سردين',
          'سلمون',
          'جمبري',
          'سبيط',
          'كابوريا',
          'رنجة',
          'سي فود',
          'تونة',
        ]) ||
        recipe.ingredients.any((i) => i.ingredient?.category == 'أسماك')) {
      return _MainDishProfile.seafood;
    }

    if (_containsAny(name, const [
      'كبسة',
      'برياني',
      'مندي',
      'مقلوبة',
      'بتر تشيكن',
      'رز بالخلطة',
      'رز بسمتي بالخلطة',
      'رز بسمتي أصفر',
      'فتة شاورما',
    ])) {
      return _MainDishProfile.gulfSpicedRice;
    }

    if (_containsAny(name, const [
      'مكرونة',
      'فوتوتشيني',
      'ألفريدو',
      'بيتزا',
      'لازانيا',
      'نجرسكو',
      'ماك آند تشيز',
      'بيستو',
      'ستيك',
      'بيكاتا',
      'ستروجانوف',
      'بفتيك',
      'نودلز',
      'كاساديا',
      'فاهيتا',
    ])) {
      return _MainDishProfile.pastaAndSteak;
    }

    if (_containsAny(name, const [
      'برجر',
      'شاورما',
      'شيش طاووق',
      'تورتيلا',
      'كريب',
      'فطير شرقي',
      'ريزو',
      'كوردون بلو',
      'سندوتش',
      'توست',
      'سوسيس',
      'حواوشي',
      'ستربس',
      'زنجر',
      'بانيه',
      'أجنحة',
      'بول فراخ',
      'كبدة',
      'سجق',
      'قوانص',
    ])) {
      return _MainDishProfile.fastWrapsAndCrispy;
    }

    if (recipe.category == 'فراخ' ||
        recipe.category == 'لحوم' ||
        recipe.category == 'طواجن' ||
        _isDuckWord(name) ||
        _containsAny(name, const [
          'محشي',
          'ورق عنب',
          'ممبار',
          'كوارع',
          'مسخن',
          'حمام',
          'مشوي',
          'كفتة',
          'ريش',
          'عكاوي',
          'موزة',
          'معمر',
          'فريك',
          'كباب حلة',
          'طاجن',
        ]) ||
        (name.contains('فتة') &&
            !_containsAny(name, const ['عدس', 'باذنجان']))) {
      return _MainDishProfile.feastGrillTagine;
    }

    return _MainDishProfile.traditionalStew;
  }

  _SideRole _detectSideRole(RecipeModel side) {
    final name = side.nameAr;
    if (name.contains('شوربة')) return _SideRole.soup;
    if (_containsAny(name, const [
      'جلاش',
      'رقاق',
      'كبيبة',
      'باف باستري',
      'فطائر',
      'جارليك بريد',
      'عيش بالتوم',
    ])) {
      return _SideRole.pastryBake;
    }
    if (_containsAny(name, const [
      'فتة',
      'بطاطا حلوة',
      'كفتة',
      'قرنبيط',
      'أجنحة',
      'برغل مفلفل',
      'مسقعة',
      'ويدجز',
      'سوتيه',
    ])) {
      return _SideRole.warmSide;
    }
    if (_containsAny(name, const [
      'طحينة',
      'ثومية',
      'تومية',
      'حمص بالطحينة',
      'بابا غنوج',
      'مخلل',
      'متخلل',
      'دقوس',
      'بصارة',
    ])) {
      return _SideRole.dipOrPickle;
    }
    if (name.contains('سلطة')) return _SideRole.freshSalad;
    return _SideRole.warmSide;
  }

  bool _hasPoultry(RecipeModel recipe) {
    final cleanName = _stripNegatedIngredients(recipe.nameAr);
    return recipe.category == 'فراخ' ||
        _isDuckWord(cleanName) ||
        _containsAny(
          cleanName,
          const [
            'فراخ',
            'دجاج',
            'بانيه',
            'ستربس',
            'شيش',
            'حمام',
            'أجنحة',
            'قوانص',
          ],
        ) ||
        recipe.ingredients.any((i) => i.ingredient?.category == 'دواجن');
  }

  bool _hasMeatOrPoultry(RecipeModel recipe) {
    final cleanName = _stripNegatedIngredients(recipe.nameAr);
    return _hasPoultry(recipe) ||
        recipe.category == 'لحوم' ||
        _containsAny(
          cleanName,
          const [
            'لحمة',
            'كفتة',
            'سجق',
            'كبدة',
            'سلامي',
            'بسطرمة',
            'لانشون',
            'ممبار',
            'كوارع',
          ],
        ) ||
        recipe.ingredients.any((i) => i.ingredient?.category == 'لحوم');
  }

  /// Matches standalone "بط" (duck) without matching "بطاطس" or "بطاطا".
  static final RegExp _duckWordRegex = RegExp(r'(?:^|\s)بط(?:\s|$)');

  /// Removes phrases like "بدون لحمة" or "بدون فراخ" before protein checks.
  static final RegExp _negatedPhraseRegex = RegExp(r'بدون\s+\S+');

  bool _isDuckWord(String text) => _duckWordRegex.hasMatch(text);

  String _stripNegatedIngredients(String text) =>
      text.replaceAll(_negatedPhraseRegex, '');

  bool _hasIngredientKeyword(RecipeModel recipe, List<String> keywords) {
    return recipe.ingredients.any((i) {
      final n = i.ingredient?.nameAr ?? '';
      return _containsAny(n, keywords);
    });
  }

  bool _containsAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }
}
