import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  // Deep forest family — studio surfaces.
  static const forest = Color(0xFF0B1712);
  static const forest2 = Color(0xFF14261C);
  static const forest3 = Color(0xFF1F3A2A);
  static const forestSoft = Color(0xFF274432);
  static const ink = forest;
  static const inkDeep = Color(0xFF07100B);
  static const inkSoft = forest2;
  static const inkRaised = forest3;

  // Cream family — editorial paper surfaces.
  static const cream = Color(0xFFF5F1E6);
  static const cream2 = Color(0xFFEAE3D3);
  static const paper = cream;
  static const paperDim = cream2;
  static const card = Color(0xFFFBF8F0);
  static const parchment = Color(0xFFFBF8F0);
  static const sand = Color(0xFFD9CDB7);

  // Accent family.
  static const orange = Color(0xFFC9552E);
  static const orangeHot = Color(0xFFDB5C2E);
  static const orangeDeep = Color(0xFFA43E1C);
  static const orangeSoft = Color(0xFFF3A379);
  static const terracotta = orange;
  static const terracottaDeep = orangeDeep;
  static const terracottaSoft = orangeSoft;
  static const lime = Color(0xFFD8F25F);
  static const limeSoft = Color(0xFFEBF8B8);
  static const gold = Color(0xFFE5C66A);
  static const bronze = Color(0xFFB19762);
  static const olive = Color(0xFF5F7A3E);
  static const sage = Color(0xFF7F8F60);
  static const sageDeep = Color(0xFF3D5F4D);
  static const sageSoft = Color(0xFFDCE9D4);
  static const mint = Color(0xFFC6E8D2);
  static const mintDeep = Color(0xFF7FB99B);

  // Text on ink.
  static const onInk = cream;
  static const onInkMuted = Color(0xA8F5F1E6);
  static const onInkFaint = Color(0x80F5F1E6);

  // Text on paper.
  static const onPaper = forest;
  static const onPaperMuted = Color(0x940B1712);
  static const onPaperFaint = Color(0x610B1712);

  // Lines & translucent layers.
  static const borderDark = Color(0x33F5F1E6);
  static const borderDarkStrong = Color(0x52F5F1E6);
  static const borderPaper = Color(0x1F0B1712);
  static const borderPaperStrong = Color(0x380B1712);
  static const glassDark = Color(0xA60B1712);
  static const glassDarkStrong = Color(0xEB09120E);
  static const glassLight = Color(0xD9F5F1E6);

  static const danger = orange;
  static const success = lime;
}

abstract final class AppText {
  static const display = TextStyle(
    fontSize: 40,
    fontWeight: FontWeight.w800,
    color: AppColors.onPaper,
    height: 1.0,
    letterSpacing: -1.5,
  );
  static const pageTitle = TextStyle(
    fontSize: 36,
    fontWeight: FontWeight.w800,
    color: AppColors.onPaper,
    height: 1.02,
    letterSpacing: -1.3,
  );
  static const title = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.onPaper,
    height: 1.25,
    letterSpacing: -0.3,
  );
  static const body = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    color: AppColors.onPaper,
    height: 1.55,
  );
  static const subtitle = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    color: AppColors.onPaperMuted,
    height: 1.5,
  );
  static const caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: AppColors.onPaperMuted,
    height: 1.35,
  );
  static const kicker = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    color: AppColors.orange,
    letterSpacing: 1.7,
    height: 1.2,
  );
}

abstract final class AppTheme {
  static ThemeData studio() {
    const scheme = ColorScheme.light(
      primary: AppColors.forest,
      onPrimary: AppColors.onInk,
      secondary: AppColors.orange,
      onSecondary: AppColors.onInk,
      surface: AppColors.card,
      onSurface: AppColors.onPaper,
      error: AppColors.orangeDeep,
      onError: AppColors.onInk,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.paper,
      canvasColor: AppColors.paper,
      fontFamily: 'NotoSansTC',
      colorScheme: scheme,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      iconTheme: const IconThemeData(color: AppColors.onPaper, size: 22),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.forest,
        contentTextStyle: const TextStyle(
          color: AppColors.onInk,
          fontFamily: 'NotoSansTC',
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.borderDark),
        ),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.orange,
        selectionColor: AppColors.orange.withValues(alpha: 0.28),
        selectionHandleColor: AppColors.orange,
      ),
    );
  }
}
