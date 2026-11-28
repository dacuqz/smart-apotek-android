import 'package:flutter/material.dart';
import '../main.dart';
import 'pos_screen.dart';
import '../services/thermal_printer_service.dart';

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  DateTime _fromDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _toDate = DateTime.now();
  String _billingTarget = '';

  bool _loading = true;
  Map<String, dynamic> _summary = {};
  List<dynamic> _sales = [];

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadReport() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get(
        '/reports/sales?from=${_fmtDate(_fromDate)}&to=${_fmtDate(_toDate)}&billing_target=$_billingTarget',
      );
      if (res['success'] == true) {
        setState(() {
          _summary = (res['summary'] as Map<String, dynamic>? ?? {});
          _sales = (res['data'] as List<dynamic>? ?? []);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Gagal memuat laporan penjualan.'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = picked;
        } else {
          _toDate = picked;
        }
      });
      _loadReport();
    }
  }

  Widget _statCard(String label, String value, Color color) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 768;

    return RefreshIndicator(
      onRefresh: _loadReport,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Filter Rentang Tanggal & Jalur
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickDate(true),
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text('Dari: ${_fmtDate(_fromDate)}', style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickDate(false),
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text('Sampai: ${_fmtDate(_toDate)}', style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final opt in [
                        ['', 'Semua'],
                        ['cash', 'Umum / Tunai'],
                        ['bpjs_prb', 'BPJS PRB'],
                        ['klinik_jkn', 'Klinik JKN'],
                      ])
                        ChoiceChip(
                          label: Text(opt[1], style: const TextStyle(fontSize: 12)),
                          selected: _billingTarget == opt[0],
                          onSelected: (_) {
                            setState(() => _billingTarget = opt[0]);
                            _loadReport();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Kartu Ringkasan KPI
          GridView.count(
            crossAxisCount: isWide ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: isWide ? 2.4 : 2.1,
            children: [
              _statCard('Total Transaksi', '${_summary['total_transactions'] ?? 0} Nota', const Color(0xFF1E293B)),
              _statCard('Total Omzet', formatRp(_summary['total_revenue'] ?? 0), const Color(0xFF0F766E)),
              _statCard('Penjualan Tunai', formatRp(_summary['cash_revenue'] ?? 0), Colors.green.shade700),
              _statCard('Tagihan PRB + JKN', formatRp(((_summary['prb_revenue'] ?? 0) as num) + ((_summary['jkn_revenue'] ?? 0) as num)), Colors.indigo.shade700),
            ],
          ),
          const SizedBox(height: 14),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_sales.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('Belum ada transaksi pada periode ini.')),
            )
          else
            ..._sales.map((s) {
              final items = (s['items'] as List<dynamic>? ?? []);
              final target = s['billing_target'] ?? 'cash';
              final badgeColor = target == 'cash'
                  ? Colors.green.shade700
                  : (target == 'bpjs_prb' ? Colors.indigo.shade700 : Colors.amber.shade800);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ExpansionTile(
                  title: Text('${s['invoice_number']} • ${s['patient_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text('${s['sale_date']} • ${s['patient_type']}', style: const TextStyle(fontSize: 11)),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(formatRp(s['total_amount']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      Text(
                        target == 'cash' ? 'LUNAS' : (target == 'bpjs_prb' ? 'PRB' : 'JKN'),
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                      ),
                    ],
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Column(
                        children: items.map((it) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text('${it['drug_name']} (${it['qty']} ${it['unit']})', style: const TextStyle(fontSize: 12))),
                              Text(formatRp(it['subtotal']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        )).toList(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final err = await ThermalPrinterService.printReceipt(s as Map<String, dynamic>);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(err ?? 'Mencetak ulang struk...'),
                                  backgroundColor: err != null ? Colors.red.shade700 : const Color(0xFF0F766E),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.print_rounded, size: 16),
                          label: const Text('Cetak Ulang Struk', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
