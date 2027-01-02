import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AppThemeMeta {
  final String key;
  final String label;
  final String subtitle;
  final Color bg;
  final Color card;
  final Color accent;
  final Color accent2;
  final bool isDark;

  const AppThemeMeta({
    required this.key,
    required this.label,
    required this.subtitle,
    required this.bg,
    required this.card,
    required this.accent,
    required this.accent2,
    required this.isDark,
  });
}

const List<AppThemeMeta> kAppThemes = [
  AppThemeMeta(
    key: 'vision_ui',
    label: 'Vision UI PRO',
    subtitle: 'Dark Cosmic Glass • Electric Blue & Cyan',
    bg: Color(0xFF060B26),
    card: Color(0xFF0F1535),
    accent: Color(0xFF0075FF),
    accent2: Color(0xFF2CD9FF),
    isDark: true,
  ),
  AppThemeMeta(
    key: 'swiss_clinical',
    label: 'Swiss Clinical Clean',
    subtitle: 'Terang Minimalis • Medical Cyan',
    bg: Color(0xFFF8FAFC),
    card: Color(0xFFFFFFFF),
    accent: Color(0xFF0891B2),
    accent2: Color(0xFF059669),
    isDark: false,
  ),
  AppThemeMeta(
    key: 'emerald_dark',
    label: 'Emerald Dark',
    subtitle: 'Gelap Modern • Emerald Green',
    bg: Color(0xFF09111A),
    card: Color(0xFF0F172A),
    accent: Color(0xFF10B981),
    accent2: Color(0xFF34D399),
    isDark: true,
  ),
  AppThemeMeta(
    key: 'royal_navy',
    label: 'Royal Navy',
    subtitle: 'Gelap Elegan • Royal Blue',
    bg: Color(0xFF0B1530),
    card: Color(0xFF101E42),
    accent: Color(0xFF2563EB),
    accent2: Color(0xFF60A5FA),
    isDark: true,
  ),
  AppThemeMeta(
    key: 'clinical_light',
    label: 'Clinical Light',
    subtitle: 'Terang Bersih • Clinical Teal',
    bg: Color(0xFFF1F5F9),
    card: Color(0xFFFFFFFF),
    accent: Color(0xFF0D9488),
    accent2: Color(0xFF0F766E),
    isDark: false,
  ),
];

AppThemeMeta getThemeMeta(String key) {
  return kAppThemes.firstWhere(
    (t) => t.key == key,
    orElse: () => kAppThemes.first,
  );
}

class AppThemeController extends ChangeNotifier {
  AppThemeController._();
  static final AppThemeController instance = AppThemeController._();

  static const String _kServerThemeKey = 'server_theme_template';
  static const String _kUserThemePrefix = 'user_theme_pref_';

  String _serverTheme = 'vision_ui';
  String _selectedPref = 'auto'; // 'auto' or theme key
  String? _activeUserKey;

  String get serverTheme => _serverTheme;
  String get selectedPref => _selectedPref;
  String get effectiveTheme => _selectedPref == 'auto' ? _serverTheme : _selectedPref;
  AppThemeMeta get meta => getThemeMeta(effectiveTheme);
  bool get isDark => meta.isDark;

  Future<void> init(String apiBaseUrl) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedServer = prefs.getString(_kServerThemeKey);
    if (cachedServer != null && cachedServer.isNotEmpty) {
      _serverTheme = cachedServer;
    }
    notifyListeners();
    // Refresh from server in background
    refreshFromServer(apiBaseUrl);
  }

  Future<void> refreshFromServer(String apiBaseUrl) async {
    try {
      final res = await http
          .get(Uri.parse('$apiBaseUrl/app-logo'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final srv = data['theme_template']?.toString();
        if (srv != null && srv.isNotEmpty && srv != _serverTheme) {
          _serverTheme = srv;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kServerThemeKey, srv);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> setActiveUser(String? userKey) async {
    final cleanKey = (userKey ?? '').trim().toLowerCase();
    _activeUserKey = cleanKey.isEmpty ? null : cleanKey;
    final prefs = await SharedPreferences.getInstance();
    if (_activeUserKey != null) {
      _selectedPref = prefs.getString('$_kUserThemePrefix$_activeUserKey') ?? 'auto';
    } else {
      _selectedPref = 'auto';
    }
    notifyListeners();
  }

  Future<void> setThemePref(String pref) async {
    _selectedPref = pref;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (_activeUserKey != null) {
      await prefs.setString('$_kUserThemePrefix$_activeUserKey', pref);
    }
  }

  ThemeData buildThemeData() {
    final m = meta;
    if (m.isDark) {
      final borderCol = m.key == 'vision_ui'
          ? const Color(0x24FFFFFF)
          : const Color(0x2694A3B8);
      final inputBg = m.key == 'vision_ui'
          ? const Color(0xFF0A102E)
          : Color.alphaBlend(const Color(0x33000000), m.card);
      final appBarBg = m.key == 'vision_ui'
          ? const Color(0xFF0A1030)
          : m.card;

      final colorScheme = ColorScheme.dark(
        primary: m.accent,
        onPrimary: Colors.white,
        secondary: m.accent2,
        onSecondary: const Color(0xFF060B26),
        surface: m.card,
        onSurface: const Color(0xFFF8FAFC),
        surfaceContainerHighest: Color.alphaBlend(const Color(0x14FFFFFF), m.card),
        outline: borderCol,
        error: const Color(0xFFF43F5E),
        onError: Colors.white,
      );

      return ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: m.bg,
        canvasColor: m.bg,
        appBarTheme: AppBarTheme(
          backgroundColor: appBarBg,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          shape: Border(bottom: BorderSide(color: borderCol)),
        ),
        drawerTheme: DrawerThemeData(
          backgroundColor: appBarBg,
          surfaceTintColor: Colors.transparent,
        ),
        cardTheme: CardThemeData(
          color: m.card,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderCol),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: m.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: borderCol),
          ),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: m.card,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
        ),
        dividerTheme: DividerThemeData(color: borderCol, thickness: 1),
        listTileTheme: ListTileThemeData(
          iconColor: const Color(0xFFA0AEC0),
          textColor: const Color(0xFFF1F5F9),
          selectedColor: m.accent2,
          selectedTileColor: m.accent.withOpacity(0.18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: inputBg,
          labelStyle: const TextStyle(color: Color(0xFFA0AEC0)),
          hintStyle: const TextStyle(color: Color(0xFF64748B)),
          prefixIconColor: const Color(0xFFA0AEC0),
          suffixIconColor: const Color(0xFFA0AEC0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderCol),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderCol),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: m.accent2, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: m.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: m.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: m.accent2,
            side: BorderSide(color: m.accent.withOpacity(0.6)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: inputBg,
          selectedColor: m.accent.withOpacity(0.28),
          labelStyle: const TextStyle(color: Color(0xFFE2E8F0)),
          side: BorderSide(color: borderCol),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        navigationRailTheme: NavigationRailThemeData(
          backgroundColor: appBarBg,
          indicatorColor: m.accent.withOpacity(0.25),
          selectedIconTheme: IconThemeData(color: m.accent2),
          selectedLabelTextStyle: TextStyle(color: m.accent2, fontWeight: FontWeight.w600),
          unselectedIconTheme: const IconThemeData(color: Color(0xFF94A3B8)),
          unselectedLabelTextStyle: const TextStyle(color: Color(0xFF94A3B8)),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: Color.alphaBlend(const Color(0x22FFFFFF), m.card),
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    // Light themes (swiss_clinical, clinical_light)
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: m.accent,
        primary: m.accent,
        secondary: m.accent2,
        surface: m.card,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: m.bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF0F172A),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        shape: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: m.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: m.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.white,
        indicatorColor: m.accent.withOpacity(0.14),
        selectedIconTheme: IconThemeData(color: m.accent),
        selectedLabelTextStyle: TextStyle(color: m.accent, fontWeight: FontWeight.w600),
        unselectedIconTheme: const IconThemeData(color: Color(0xFF64748B)),
        unselectedLabelTextStyle: const TextStyle(color: Color(0xFF475569)),
      ),
    );
  }

  static void showThemePicker(BuildContext context) {
    final ctrl = AppThemeController.instance;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return AnimatedBuilder(
          animation: ctrl,
          builder: (ctx, _) {
            final serverMeta = getThemeMeta(ctrl.serverTheme);
            final cs = Theme.of(ctx).colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: cs.outline,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Icon(Icons.palette_rounded, color: cs.primary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Pilih Tema Tampilan',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pilihan tema disimpan khusus untuk akun Anda di perangkat ini.',
                      style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.65)),
                    ),
                    const SizedBox(height: 14),
                    // Option: Follow Server Theme
                    _ThemeOptionTile(
                      selected: ctrl.selectedPref == 'auto',
                      title: 'Ikuti Tema Server (Otomatis)',
                      subtitle: 'Saat ini di server: ${serverMeta.label}',
                      bg: serverMeta.bg,
                      card: serverMeta.card,
                      accent: serverMeta.accent,
                      accent2: serverMeta.accent2,
                      onTap: () {
                        ctrl.setThemePref('auto');
                        Navigator.pop(ctx);
                      },
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 16),
                    ...kAppThemes.map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _ThemeOptionTile(
                            selected: ctrl.selectedPref == t.key,
                            title: t.label,
                            subtitle: t.subtitle,
                            bg: t.bg,
                            card: t.card,
                            accent: t.accent,
                            accent2: t.accent2,
                            onTap: () {
                              ctrl.setThemePref(t.key);
                              Navigator.pop(ctx);
                            },
                          ),
                        )),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  final bool selected;
  final String title;
  final String subtitle;
  final Color bg;
  final Color card;
  final Color accent;
  final Color accent2;
  final VoidCallback onTap;

  const _ThemeOptionTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.bg,
    required this.card,
    required this.accent,
    required this.accent2,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected ? cs.primary.withOpacity(0.14) : Colors.transparent,
          border: Border.all(
            color: selected ? cs.primary : cs.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            // Mini swatch preview
            Container(
              width: 44,
              height: 36,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: accent2, shape: BoxShape.circle),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(0.68)),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: cs.primary, size: 22),
          ],
        ),
      ),
    );
  }
}
