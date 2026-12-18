import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThermalPrinterService {
  static const String _keyMac = 'bt_printer_mac';
  static const String _keyName = 'bt_printer_name';
  static const String _keyWidth = 'bt_printer_width'; // 32 (58mm) atau 48 (80mm)

  static Future<bool> _ensurePermissions() async {
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  static String _rp(num value) {
    final intVal = value.round();
    final str = intVal.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write('.');
      buf.write(str[i]);
    }
    return '${intVal < 0 ? '-Rp ' : 'Rp '}$buf';
  }

  static String _ascii(String input) {
    return input.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  }

  static String _row(String left, String right, int width) {
    final l = _ascii(left);
    final r = _ascii(right);
    final space = width - l.length - r.length;
    if (space >= 1) {
      return '$l${' ' * space}$r\n';
    }
    final maxLeft = (width - r.length - 1).clamp(4, width);
    final clipped = l.length > maxLeft ? l.substring(0, maxLeft) : l;
    return '$clipped $r\n';
  }

  static Future<void> showPrinterSettingsDialog(BuildContext context) async {
    final granted = await _ensurePermissions();
    if (!granted) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin Bluetooth diperlukan untuk mencari printer.')),
        );
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    String? savedMac = prefs.getString(_keyMac);
    int paperWidth = prefs.getInt(_keyWidth) ?? 32;
    List<BluetoothInfo> devices = [];
    bool loading = true;

    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          if (loading) {
            loading = false;
            PrintBluetoothThermal.pairedBluetooths.then((list) {
              setD(() => devices = list);
            });
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.print_rounded, color: Color(0xFF006CB5)),
                SizedBox(width: 8),
                Text('Printer Thermal Bluetooth', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ukuran Kertas:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 32, label: Text('58 mm')),
                        ButtonSegment(value: 48, label: Text('80 mm')),
                      ],
                      selected: {paperWidth},
                      onSelectionChanged: (s) async {
                        paperWidth = s.first;
                        await prefs.setInt(_keyWidth, paperWidth);
                        setD(() {});
                      },
                    ),
                    const Divider(height: 20),
                    const Text(
                      'Perangkat Bluetooth Terpasang (Paired):',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Pastikan printer sudah dipasangkan (pair) lewat Pengaturan Bluetooth Android.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    if (devices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: Text('Belum ada perangkat Bluetooth terdeteksi.', style: TextStyle(fontSize: 12))),
                      )
                    else
                      ...devices.map((d) {
                        final selected = d.macAdress == savedMac;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            selected ? Icons.check_circle : Icons.bluetooth,
                            color: selected ? const Color(0xFF006CB5) : Colors.blueGrey,
                          ),
                          title: Text(d.name.isNotEmpty ? d.name : 'Printer Bluetooth', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          subtitle: Text(d.macAdress, style: const TextStyle(fontSize: 11)),
                          onTap: () async {
                            await prefs.setString(_keyMac, d.macAdress);
                            await prefs.setString(_keyName, d.name);
                            setD(() => savedMac = d.macAdress);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('Printer dipilih: ${d.name}')),
                              );
                            }
                          },
                        );
                      }),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  final list = await PrintBluetoothThermal.pairedBluetooths;
                  setD(() => devices = list);
                },
                child: const Text('Refresh'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      ),
    );
  }

  static Future<String?> printReceipt(Map<String, dynamic> receipt) async {
    final granted = await _ensurePermissions();
    if (!granted) return 'Izin Bluetooth belum diberikan.';

    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) return 'Bluetooth HP belum aktif.';

    final prefs = await SharedPreferences.getInstance();
    final mac = prefs.getString(_keyMac);
    if (mac == null || mac.isEmpty) {
      return 'Printer belum dipilih. Tekan ikon Printer di pojok kanan atas terlebih dahulu.';
    }

    final pharmacyName = prefs.getString('pharmacy_name') ?? 'APOTEK MARANATHA';
    final width = prefs.getInt(_keyWidth) ?? 32;
    final line = '${'-' * width}\n';

    bool connected = await PrintBluetoothThermal.connectionStatus;
    if (!connected) {
      connected = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    }
    if (!connected) {
      return 'Gagal terhubung ke printer Bluetooth. Pastikan printer menyala.';
    }

    final List<int> bytes = [];
    // Reset printer
    bytes.addAll([0x1B, 0x40]);

    // Header (Center + Bold)
    bytes.addAll([0x1B, 0x61, 0x01, 0x1B, 0x45, 0x01]);
    bytes.addAll(utf8.encode('${_ascii(pharmacyName.toUpperCase())}\n'));
    bytes.addAll([0x1B, 0x45, 0x00]);
    bytes.addAll(utf8.encode('Struk Pembelian Obat\n'));
    bytes.addAll([0x1B, 0x61, 0x00]);
    bytes.addAll(utf8.encode(line));

    // Info Nota
    bytes.addAll(utf8.encode('Nota  : ${_ascii('${receipt['invoice_number'] ?? '-'}')}\n'));
    bytes.addAll(utf8.encode('Tgl   : ${_ascii('${receipt['sale_date'] ?? '-'}')}\n'));
    bytes.addAll(utf8.encode('Pasien: ${_ascii('${receipt['patient_name'] ?? 'Umum'}')}\n'));
    bytes.addAll(utf8.encode(line));

    // Daftar Item
    final items = (receipt['items'] as List<dynamic>? ?? []);
    for (final it in items) {
      final name = _ascii('${it['drug_name'] ?? '-'}');
      final qty = '${it['qty'] ?? 0} ${it['unit'] ?? ''}';
      final price = _rp((it['sell_price'] as num?) ?? 0);
      final sub = _rp((it['subtotal'] as num?) ?? 0);
      bytes.addAll(utf8.encode('$name\n'));
      bytes.addAll(utf8.encode(_row('  $qty x $price', sub, width)));
    }

    bytes.addAll(utf8.encode(line));

    // Total & Pembayaran
    bytes.addAll([0x1B, 0x45, 0x01]);
    bytes.addAll(utf8.encode(_row('TOTAL', _rp((receipt['total_amount'] as num?) ?? 0), width)));
    bytes.addAll([0x1B, 0x45, 0x00]);

    final target = receipt['billing_target'] ?? 'cash';
    if (target == 'cash') {
      bytes.addAll(utf8.encode(_row('Bayar Tunai', _rp((receipt['paid_amount'] as num?) ?? 0), width)));
      bytes.addAll(utf8.encode(_row('Kembalian', _rp((receipt['change_amount'] as num?) ?? 0), width)));
    } else {
      final label = target == 'bpjs_prb' ? 'Tagihan BPJS PRB' : 'Tagihan Klinik JKN';
      bytes.addAll(utf8.encode('Status: $label\n'));
    }

    bytes.addAll(utf8.encode(line));
    bytes.addAll([0x1B, 0x61, 0x01]);
    bytes.addAll(utf8.encode('Terima Kasih - Semoga Lekas Sembuh\n\n\n'));
    bytes.addAll([0x1B, 0x61, 0x00]);

    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    return ok ? null : 'Gagal mengirim data cetak ke printer.';
  }
}
