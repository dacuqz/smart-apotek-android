import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';

class AppUpdateService {
  static bool _hasCheckedThisSession = false;

  static Future<void> checkUpdate(
    BuildContext context, {
    bool silent = false,
  }) async {
    if (silent && _hasCheckedThisSession) return;
    _hasCheckedThisSession = true;

    try {
      final info = await PackageInfo.fromPlatform();
      final currentCode = int.tryParse(info.buildNumber) ?? 1;
      final res = await ApiClient.get('/app-version');

      if (!context.mounted) return;

      if (res['success'] != true || res['file_exists'] != true) {
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Informasi pembaruan belum tersedia di server.')),
          );
        }
        return;
      }

      final serverCode = (res['version_code'] as num?)?.toInt() ?? 0;
      final serverName = (res['version_name'] ?? '').toString();
      final notes = (res['release_notes'] ?? 'Pembaruan aplikasi tersedia.').toString();
      final sizeMb = res['file_size_mb'] ?? 0;
      final forceUpdate = res['force_update'] == true;
      final downloadUrl = (res['download_url'] ?? '').toString();

      if (serverCode > currentCode && downloadUrl.isNotEmpty) {
        await showDialog<void>(
          context: context,
          barrierDismissible: !forceUpdate,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.system_update_rounded, color: Color(0xFF0F766E)),
                SizedBox(width: 8),
                Text('Update Tersedia', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Versi terpasang : v${info.version} (Build $currentCode)'),
                Text(
                  'Versi terbaru    : v$serverName (Build $serverCode)',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                ),
                Text('Ukuran file      : $sizeMb MB'),
                const SizedBox(height: 12),
                const Text('Catatan Pembaruan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 4),
                Text(notes, style: const TextStyle(fontSize: 13)),
              ],
            ),
            actions: [
              if (!forceUpdate)
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Nanti'),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E)),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Unduh & Pasang'),
                onPressed: () async {
                  final uri = Uri.parse(downloadUrl);
                  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                  if (!launched && ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Gagal membuka browser untuk mengunduh APK.')),
                    );
                  }
                },
              ),
            ],
          ),
        );
      } else if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Maranatha POS sudah versi terbaru (v${info.version}).'),
            backgroundColor: const Color(0xFF0F766E),
          ),
        );
      }
    } catch (_) {
      if (!silent && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Gagal mengecek pembaruan ke server.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }
}
