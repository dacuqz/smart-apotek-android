import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'services/thermal_printer_service.dart';
import 'screens/pos_screen.dart';
import 'screens/sales_report_screen.dart';
import 'screens/master_drugs_screen.dart';
import 'screens/stock_card_screen.dart';
import 'screens/patients_screen.dart';
import 'screens/purchase_orders_screen.dart';
import 'screens/ai_assistant_screen.dart';
import 'services/app_update_service.dart';
import 'theme/app_theme.dart';

const String kApiBaseUrl = 'https://apotek.maranatha.id/api';
const String kFallbackLogoAsset = 'assets/images/logo_maranatha.png';

/// Cache-busting timestamp so logo updates are picked up immediately.
final int _logoCacheBust = DateTime.now().millisecondsSinceEpoch;

/// Fetches the public app logo URL from the server. Returns null on failure.
Future<String?> fetchAppLogoUrl() async {
  try {
    final res = await http.get(Uri.parse('$kApiBaseUrl/app-logo'));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final url = data['logo_url']?.toString();
      if (url != null && url.isNotEmpty) {
        final sep = url.contains('?') ? '&' : '?';
        return '$url${sep}v=$_logoCacheBust';
      }
    }
  } catch (_) {}
  return null;
}

/// Reusable logo widget with network image + asset fallback.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: fetchAppLogoUrl(),
      builder: (context, snap) {
        final url = snap.data;
        if (url != null && url.isNotEmpty) {
          return Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Image.asset(
              kFallbackLogoAsset,
              width: size,
              height: size,
              fit: BoxFit.contain,
            ),
          );
        }
        return Image.asset(
          kFallbackLogoAsset,
          width: size,
          height: size,
          fit: BoxFit.contain,
        );
      },
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppThemeController.instance.init(kApiBaseUrl);
  runApp(const ApotekApp());
}

class ApotekApp extends StatelessWidget {
  const ApotekApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppThemeController.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Maranatha POS',
          debugShowCheckedModeBanner: false,
          theme: AppThemeController.instance.buildThemeData(),
          home: const AuthGate(),
        );
      },
    );
  }
}

class ApiClient {
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token');
  }

  static Future<Map<String, String>> _headers() async {
    final token = await getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl$path'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data['_status'] = res.statusCode;
    return data;
  }

  static Future<Map<String, dynamic>> get(String path) async {
    final res = await http.get(
      Uri.parse('$kApiBaseUrl$path'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data['_status'] = res.statusCode;
    return data;
  }

  static Future<Map<String, dynamic>> delete(String path) async {
    final res = await http.delete(
      Uri.parse('$kApiBaseUrl$path'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data['_status'] = res.statusCode;
    return data;
  }

  static Future<Map<String, dynamic>> postMultipart(
    String path,
    Map<String, String> fields, {
    String? fileField,
    File? file,
  }) async {
    final token = await getToken();
    final req = http.MultipartRequest('POST', Uri.parse('$kApiBaseUrl$path'));
    req.headers['Accept'] = 'application/json';
    if (token != null) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    req.fields.addAll(fields);
    if (fileField != null && file != null) {
      req.files.add(await http.MultipartFile.fromPath(fileField, file.path));
    }
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data['_status'] = res.statusCode;
    return data;
  }

}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _loading = true;
  bool _loggedIn = false;
  String _userName = '';
  String _userRole = '';
  String _pharmacyName = 'Apotek Maranatha';
  String _avatarUrl = '';
  List<String> _permissions = [];

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    if (token != null && token.isNotEmpty) {
      try {
        final res = await ApiClient.get('/me');
        if (res['_status'] == 200 && res['success'] == true) {
          final u = res['user'] as Map<String, dynamic>;
          await AppThemeController.instance.setActiveUser(
            (u['username'] ?? u['email'] ?? u['id'] ?? u['name'])?.toString(),
          );
          setState(() {
            _loggedIn = true;
            _userName = u['name'] ?? '';
            _userRole = u['role'] ?? '';
            _pharmacyName = u['pharmacy_name'] ?? 'Apotek Maranatha';
            _avatarUrl = (u['avatar_url'] ?? '').toString();
            _permissions = List<String>.from(u['permissions'] ?? []);
            _loading = false;
          });
          return;
        }
      } catch (_) {}
    }
    setState(() {
      _loggedIn = false;
      _loading = false;
    });
  }

  Future<void> _onLoggedIn(Map<String, dynamic> user, String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await prefs.setString('pharmacy_name', (user['pharmacy_name'] ?? 'Apotek Maranatha').toString());
    await AppThemeController.instance.setActiveUser(
      (user['username'] ?? user['email'] ?? user['id'] ?? user['name'])?.toString(),
    );
    setState(() {
      _loggedIn = true;
      _userName = user['name'] ?? '';
      _userRole = user['role'] ?? '';
      _pharmacyName = user['pharmacy_name'] ?? 'Apotek Maranatha';
      _avatarUrl = (user['avatar_url'] ?? '').toString();
      _permissions = List<String>.from(user['permissions'] ?? []);
    });
  }

  void _onAvatarUpdated(String newUrl) {
    setState(() => _avatarUrl = newUrl);
  }

  Future<void> _logout() async {
    try {
      await ApiClient.post('/logout', {});
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await AppThemeController.instance.setActiveUser(null);
    setState(() => _loggedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_loggedIn) {
      return LoginScreen(onLoginSuccess: _onLoggedIn);
    }
    return MainShell(
      userName: _userName,
      userRole: _userRole,
      pharmacyName: _pharmacyName,
      avatarUrl: _avatarUrl,
      permissions: _permissions,
      onLogout: _logout,
      onAvatarUpdated: _onAvatarUpdated,
    );
  }
}

class LoginScreen extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic> user, String token) onLoginSuccess;
  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ApiClient.post('/login', {
        'username': _usernameCtrl.text.trim(),
        'password': _passCtrl.text,
        'device_name': 'android-flutter',
      });
      if (res['_status'] == 200 && res['success'] == true) {
        await widget.onLoginSuccess(
          res['user'] as Map<String, dynamic>,
          res['token'] as String,
        );
      } else {
        setState(() => _error = res['message'] ?? 'Login gagal.');
      }
    } catch (e) {
      setState(() => _error = 'Tidak dapat terhubung ke server.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final meta = AppThemeController.instance.meta;

    return Scaffold(
      body: Container(
        decoration: isDark
            ? BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.7, -0.8),
                  radius: 1.4,
                  colors: [
                    meta.accent.withOpacity(0.24),
                    meta.bg,
                  ],
                ),
              )
            : null,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 8,
                right: 12,
                child: IconButton(
                  tooltip: 'Ganti Tema',
                  icon: Icon(Icons.palette_outlined, color: cs.onSurface.withOpacity(0.75)),
                  onPressed: () => AppThemeController.showThemePicker(context),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Card(
                      elevation: isDark ? 0 : 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isDark ? Colors.white.withOpacity(0.14) : cs.outline.withOpacity(0.25),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white : meta.accent.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: isDark
                                    ? [BoxShadow(color: meta.accent.withOpacity(0.35), blurRadius: 18, offset: const Offset(0, 6))]
                                    : null,
                              ),
                              child: const AppLogo(size: 56),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Apotek Maranatha',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Masuk dengan akun aplikasi apotek',
                              style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.65)),
                            ),
                            const SizedBox(height: 24),
                            if (_error != null) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0x28F43F5E) : Colors.red.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isDark ? const Color(0x66FB7185) : Colors.red.shade200,
                                  ),
                                ),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFFFDA4AF) : Colors.red.shade800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            TextField(
                              controller: _usernameCtrl,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Username',
                                hintText: 'Masukkan username',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _passCtrl,
                              obscureText: _obscure,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: FilledButton(
                                onPressed: _busy ? null : _submit,
                                child: _busy
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Text('Masuk', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuItem {
  final String label;
  final IconData icon;
  final Widget page;
  const _MenuItem(this.label, this.icon, this.page);
}

class MainShell extends StatefulWidget {
  final String userName;
  final String userRole;
  final String pharmacyName;
  final String avatarUrl;
  final List<String> permissions;
  final VoidCallback onLogout;
  final ValueChanged<String> onAvatarUpdated;

  const MainShell({
    super.key,
    required this.userName,
    required this.userRole,
    required this.pharmacyName,
    required this.avatarUrl,
    required this.permissions,
    required this.onLogout,
    required this.onAvatarUpdated,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;

  // Posisi floating MIRA (relatif terhadap pojok kanan bawah body)
  Offset _miraOffset = const Offset(16, 16);
  bool _miraDragging = false;

  late String _avatarUrl = widget.avatarUrl;
  bool _uploadingAvatar = false;

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl) {
      _avatarUrl = widget.avatarUrl;
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Ambil dari Kamera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 800,
    );
    if (picked == null) return;

    setState(() => _uploadingAvatar = true);
    try {
      final res = await ApiClient.postMultipart(
        '/me/avatar',
        {},
        fileField: 'avatar',
        file: File(picked.path),
      );
      if (res['success'] == true) {
        final newUrl = (res['avatar_url'] ?? '').toString();
        if (newUrl.isNotEmpty) {
          setState(() => _avatarUrl = newUrl);
          widget.onAvatarUpdated(newUrl);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Foto profil berhasil diperbarui.')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res['message'] ?? 'Gagal mengunggah foto profil.')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kesalahan jaringan saat mengunggah foto.')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Widget _buildAvatar({double radius = 28}) {
    final hasPhoto = _avatarUrl.isNotEmpty;
    return GestureDetector(
      onTap: _pickAndUploadAvatar,
      child: Stack(
        children: [
          CircleAvatar(
            radius: radius,
            backgroundColor: Colors.white24,
            backgroundImage: hasPhoto ? NetworkImage(_avatarUrl) : null,
            child: hasPhoto
                ? null
                : Text(
                    _initials(widget.userName),
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: radius * 0.7,
                    ),
                  ),
          ),
          if (_uploadingAvatar)
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.black38,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ),
              ),
            ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.camera_alt_rounded, size: 12, color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ],
      ),
    );
  }

  bool get _isOnMiraTab => _menus[_selectedIndex].page is AiAssistantScreen;

  void _openMiraSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final h = MediaQuery.of(ctx).size.height * 0.85;
        return SizedBox(
          height: h,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: Material(
              color: Theme.of(ctx).scaffoldBackgroundColor,
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const Expanded(child: AiAssistantScreen()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdateService.checkUpdate(context, silent: true);
    });
  }

  bool _canAccess(List<String> keys) {
    if (widget.userRole.toLowerCase() == 'admin' || widget.permissions.isEmpty) return true;
    return widget.permissions.any((p) => keys.any((k) => p.toLowerCase().contains(k)));
  }

  late final List<_MenuItem> _menus = (() {
    final all = <_MenuItem>[
      if (_canAccess(['opname'])) const _MenuItem('Stock Opname', Icons.qr_code_scanner_rounded, StockOpnameScreen()),
      if (_canAccess(['pos', 'sale'])) const _MenuItem('Point of Sales', Icons.point_of_sale_rounded, PosScreen()),
      if (_canAccess(['drug'])) const _MenuItem('Master Obat', Icons.medication_rounded, MasterDrugsScreen()),
      if (_canAccess(['report', 'sale', 'pos'])) const _MenuItem('Laporan', Icons.bar_chart_rounded, SalesReportScreen()),
      if (_canAccess(['drug', 'stock'])) const _MenuItem('Kartu Stok', Icons.inventory_2_outlined, StockCardScreen()),
      if (_canAccess(['patient'])) const _MenuItem('Data Pasien', Icons.people_outline_rounded, PatientsScreen()),
      if (_canAccess(['purchase', 'po'])) const _MenuItem('Pemesanan', Icons.local_shipping_outlined, PurchaseOrdersScreen()),
      const _MenuItem('MIRA AI', Icons.smart_toy_rounded, AiAssistantScreen()),
    ];
    return all.isNotEmpty ? all : const [_MenuItem('Stock Opname', Icons.qr_code_scanner_rounded, StockOpnameScreen())];
  })();

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 768;
    final cs = Theme.of(context).colorScheme;
    final appBarFg = Theme.of(context).appBarTheme.foregroundColor ?? cs.onSurface;
    final themeMeta = AppThemeController.instance.meta;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_menus[_selectedIndex].label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text(
              '${widget.pharmacyName} • ${widget.userName} (${widget.userRole})',
              style: TextStyle(fontSize: 11, color: appBarFg.withOpacity(0.72)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ganti Tema',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => AppThemeController.showThemePicker(context),
          ),
          IconButton(
            tooltip: 'MIRA AI Assistant',
            icon: const Icon(Icons.smart_toy_rounded),
            onPressed: () {
              final idx = _menus.indexWhere((m) => m.page is AiAssistantScreen);
              if (idx >= 0) setState(() => _selectedIndex = idx);
            },
          ),
          IconButton(
            tooltip: 'Cek Update Aplikasi',
            icon: const Icon(Icons.system_update_rounded),
            onPressed: () => AppUpdateService.checkUpdate(context),
          ),
          IconButton(
            tooltip: 'Printer Bluetooth',
            icon: const Icon(Icons.print_rounded),
            onPressed: () => ThermalPrinterService.showPrinterSettingsDialog(context),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      drawer: isTablet
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [themeMeta.accent, themeMeta.isDark ? themeMeta.card : themeMeta.accent2],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const AppLogo(size: 32),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.pharmacyName,
                                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _buildAvatar(radius: 26),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(widget.userName, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 2),
                                    Text(widget.userRole.toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _menus.length,
                        itemBuilder: (ctx, i) {
                          final m = _menus[i];
                          return ListTile(
                            leading: Icon(m.icon),
                            title: Text(m.label),
                            selected: _selectedIndex == i,
                            onTap: () {
                              setState(() => _selectedIndex = i);
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.palette_outlined, color: cs.primary),
                      title: const Text('Ganti Tema'),
                      subtitle: Text(
                        AppThemeController.instance.selectedPref == 'auto'
                            ? 'Otomatis (${themeMeta.label})'
                            : themeMeta.label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        AppThemeController.showThemePicker(context);
                      },
                    ),
                  ],
                ),
              ),
            ),
      body: Stack(
        children: [
          isTablet
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                      labelType: NavigationRailLabelType.all,
                      destinations: _menus
                          .map((m) => NavigationRailDestination(icon: Icon(m.icon), label: Text(m.label)))
                          .toList(),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: _menus[_selectedIndex].page),
                  ],
                )
              : _menus[_selectedIndex].page,
          if (!_isOnMiraTab)
            Positioned(
              right: _miraOffset.dx,
              bottom: _miraOffset.dy,
              child: GestureDetector(
                onTap: _openMiraSheet,
                onPanStart: (_) => setState(() => _miraDragging = true),
                onPanEnd: (_) => setState(() => _miraDragging = false),
                onPanUpdate: (details) {
                  final size = MediaQuery.of(context).size;
                  final newDx = (_miraOffset.dx - details.delta.dx).clamp(0.0, size.width - 64.0);
                  final newDy = (_miraOffset.dy - details.delta.dy).clamp(0.0, size.height - 64.0);
                  setState(() => _miraOffset = Offset(newDx, newDy));
                },
                child: AnimatedScale(
                  scale: _miraDragging ? 1.1 : 1.0,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.18),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/images/mira_idle.png',
                      width: 64,
                      height: 64,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: (isTablet || _menus.length < 2)
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex < 4 ? _selectedIndex : 0,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: _menus
                  .take(4)
                  .map((m) => NavigationDestination(icon: Icon(m.icon), label: m.label))
                  .toList(),
            ),
    );
  }
}

class _ComingSoonPage extends StatelessWidget {
  final String title;
  final String stage;
  const _ComingSoonPage({required this.title, required this.stage});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.construction_rounded, size: 54, color: Colors.teal.shade300),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Modul ini dijadwalkan pada $stage.', style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// MODUL STOCK OPNAME + SCANNER BARCODE KAMERA NATIVE
// =========================================================================
class StockOpnameScreen extends StatefulWidget {
  const StockOpnameScreen({super.key});

  @override
  State<StockOpnameScreen> createState() => _StockOpnameScreenState();
}

class _StockOpnameScreenState extends State<StockOpnameScreen> {
  final _searchCtrl = TextEditingController();
  final _actualQtyCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _loadingHistory = true;
  bool _searching = false;
  bool _submitting = false;
  bool _showAdjustForm = false;

  List<dynamic> _history = [];
  List<dynamic> _matches = [];
  Map<String, dynamic>? _selectedDrug;
  Map<String, dynamic>? _selectedBatch;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _loadingHistory = true);
    try {
      final res = await ApiClient.get('/opnames');
      if (res['success'] == true) {
        setState(() => _history = res['data'] as List<dynamic>);
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingHistory = false);
  }

  Future<void> _openScanner() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (scanned != null && scanned.trim().isNotEmpty) {
      _searchCtrl.text = scanned.trim();
      await _lookupDrug(scanned.trim());
    }
  }

  Future<void> _lookupDrug(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;

    setState(() {
      _searching = true;
      _matches = [];
      _selectedDrug = null;
      _selectedBatch = null;
      _showAdjustForm = false;
    });

    try {
      final res = await ApiClient.get('/opnames/lookup?code=${Uri.encodeQueryComponent(q)}');
      if (res['found'] == true) {
        if (res['exact'] == true && res['drug'] != null) {
          _selectDrug(res['drug'] as Map<String, dynamic>);
        } else {
          setState(() => _matches = res['matches'] as List<dynamic>);
        }
      } else {
        _showSnack(res['message'] ?? 'Obat tidak ditemukan.', isError: true);
      }
    } catch (e) {
      _showSnack('Gagal mengambil data dari server.', isError: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _selectDrug(Map<String, dynamic> drug) {
    final batches = (drug['batches'] as List<dynamic>? ?? []);
    setState(() {
      _selectedDrug = drug;
      _matches = [];
      _selectedBatch = batches.isNotEmpty ? batches.first as Map<String, dynamic> : null;
      _showAdjustForm = false;
      _notesCtrl.clear();
      _actualQtyCtrl.text = '${_currentSystemQty()}';
    });
  }

  int _currentSystemQty() {
    if (_selectedBatch != null) {
      return (_selectedBatch!['stock_qty'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  Future<void> _submitOpname(String mode) async {
    if (_selectedDrug == null) return;

    final int actualQty = mode == 'match'
        ? _currentSystemQty()
        : (int.tryParse(_actualQtyCtrl.text.trim()) ?? -1);

    if (actualQty < 0) {
      _showSnack('Masukkan jumlah stok fisik yang valid (minimal 0).', isError: true);
      return;
    }

    setState(() => _submitting = true);
    final today = DateTime.now().toIso8601String().substring(0, 10);

    try {
      final res = await ApiClient.post('/opnames', {
        'drug_batch_id': _selectedBatch?['id'],
        'drug_id': _selectedDrug!['id'],
        'opname_date': today,
        'actual_qty': actualQty,
        'mode': mode,
        'notes': mode == 'match' ? '' : _notesCtrl.text.trim(),
      });

      if (res['success'] == true) {
        _showSnack(res['message'] ?? 'Stock opname tersimpan.');
        setState(() {
          if (res['opname'] != null) {
            _history.insert(0, res['opname']);
          }
          _selectedDrug = null;
          _selectedBatch = null;
          _showAdjustForm = false;
          _searchCtrl.clear();
        });
      } else {
        _showSnack(res['message'] ?? 'Gagal menyimpan.', isError: true);
      }
    } catch (e) {
      _showSnack('Kesalahan jaringan saat menyimpan.', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : const Color(0xFF0F766E),
      ),
    );
  }

  Widget _buildScannerPanel() {
    final batches = (_selectedDrug?['batches'] as List<dynamic>? ?? []);
    final sysQty = _currentSystemQty();
    final typedQty = int.tryParse(_actualQtyCtrl.text.trim());
    final diff = typedQty != null ? typedQty - sysQty : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Tombol Utama Scan Kamera
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: _openScanner,
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 24),
            label: const Text('SCAN BARCODE (KAMERA)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Input Manual Barcode / Nama
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onSubmitted: _lookupDrug,
                decoration: InputDecoration(
                  hintText: 'Atau ketik kode / nama obat...',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: _searching ? null : () => _lookupDrug(_searchCtrl.text),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _searching
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Cek'),
            ),
          ],
        ),

        // Daftar pilihan jika nama cocok lebih dari 1 obat
        if (_matches.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Pilih Obat:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 6),
          ..._matches.map((m) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(m['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${m['barcode']} • ${m['category']}'),
                  trailing: Chip(label: Text('${m['total_stock']} ${m['unit']}')),
                  onTap: () => _selectDrug(m as Map<String, dynamic>),
                ),
              )),
        ],

        // Kartu Hasil Scan Obat
        if (_selectedDrug != null) ...[
          const SizedBox(height: 16),
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF0F766E), width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Chip(
                        label: Text(_selectedDrug!['stock_channel'] ?? '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        visualDensity: VisualDensity.compact,
                      ),
                      Chip(
                        label: Text(_selectedDrug!['barcode'] ?? '', style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedDrug!['name'] ?? '-',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  // Kotak Besar Stok Inventory Saat Ini
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(0.35)),
                    ),
                    child: Column(
                      children: [
                        Text('STOK INVENTORY SAAT INI', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.secondary)),
                        const SizedBox(height: 4),
                        Text(
                          '${_selectedDrug!['total_stock']} ${_selectedDrug!['unit']}',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (batches.isNotEmpty) ...[
                    const Text('Batch yang Dicek:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      value: _selectedBatch?['id'] as int?,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: batches.map<DropdownMenuItem<int>>((b) {
                        return DropdownMenuItem<int>(
                          value: b['id'] as int,
                          child: Text(
                            'Batch ${b['batch_number']} | ED ${b['expired_date']} | Stok: ${b['stock_qty']}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        final found = batches.firstWhere((b) => b['id'] == val);
                        setState(() {
                          _selectedBatch = found as Map<String, dynamic>;
                          _actualQtyCtrl.text = '${_currentSystemQty()}';
                        });
                      },
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.withOpacity(0.45)),
                      ),
                      child: const Text(
                        'Obat ini belum memiliki batch (stok 0). Jika perlu penyesuaian, batch opname akan dibuat otomatis.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // 2 Pilihan: Cocok vs Perlu Penyesuaian
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _submitting ? null : () => _submitOpname('match'),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Cocok Real', style: TextStyle(fontWeight: FontWeight.bold)),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => setState(() {
                                    _showAdjustForm = true;
                                    _actualQtyCtrl.text = '${_currentSystemQty()}';
                                  }),
                          icon: const Icon(Icons.edit_note_rounded),
                          label: const Text('Penyesuaian', style: TextStyle(fontWeight: FontWeight.bold)),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Form Penyesuaian Stok Real
                  if (_showAdjustForm) ...[
                    const Divider(height: 28),
                    TextField(
                      controller: _actualQtyCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Jumlah Stok Fisik Real (${_selectedDrug!['unit']})',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Selisih (Real - Sistem):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          Text(
                            diff == null ? '-' : '${diff > 0 ? '+' : ''}$diff ${_selectedDrug!['unit']}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: diff == null || diff == 0
                                  ? Colors.green.shade700
                                  : (diff > 0 ? Colors.blue.shade700 : Colors.red.shade700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Catatan / Alasan Penyesuaian',
                        hintText: 'Contoh: Rusak, ED, atau selisih hitung rak',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        onPressed: _submitting ? null : () => _submitOpname('adjust'),
                        child: _submitting
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Simpan Penyesuaian Stok', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHistoryPanel() {
    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: _loadingHistory
          ? const Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 80),
                    Center(child: Text('Belum ada riwayat Stock Opname.')),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _history.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final op = _history[i] as Map<String, dynamic>;
                    final diff = (op['difference_qty'] as num?)?.toInt() ?? 0;
                    final diffColor = diff == 0
                        ? Colors.green.shade700
                        : (diff > 0 ? Colors.blue.shade700 : Colors.red.shade700);
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(op['drug_name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          '${op['date']} • Batch: ${op['batch_number']}\nSistem: ${op['system_qty']} → Real: ${op['actual_qty']} (${op['notes']})',
                          style: const TextStyle(fontSize: 12),
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          '${diff > 0 ? '+' : ''}$diff',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: diffColor),
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 900;

    if (isTablet) {
      return Row(
        children: [
          Expanded(flex: 5, child: _buildScannerPanel()),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Riwayat Opname Terbaru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                Expanded(child: _buildHistoryPanel()),
              ],
            ),
          ),
        ],
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const Material(
            color: Colors.white,
            child: TabBar(
              tabs: [
                Tab(icon: Icon(Icons.qr_code_scanner), text: 'Scan & Cek Stok'),
                Tab(icon: Icon(Icons.history), text: 'Riwayat'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildScannerPanel(),
                _buildHistoryPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Barcode Obat'),
        actions: [
          IconButton(
            icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
            onPressed: () {
              _controller.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_handled) return;
              final barcodes = capture.barcodes;
              if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                _handled = true;
                Navigator.pop(context, barcodes.first.rawValue);
              }
            },
          ),
          Center(
            child: Container(
              width: 260,
              height: 150,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.tealAccent, width: 3),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const Positioned(
            bottom: 32,
            left: 24,
            right: 24,
            child: Text(
              'Arahkan kamera ke barcode kemasan obat',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(blurRadius: 6, color: Colors.black)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
