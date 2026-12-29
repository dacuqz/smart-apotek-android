import 'package:flutter/material.dart';
import '../main.dart';

class StockCardScreen extends StatefulWidget {
  const StockCardScreen({super.key});

  @override
  State<StockCardScreen> createState() => _StockCardScreenState();
}

class _StockCardScreenState extends State<StockCardScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }
  DateTime _fromDate = DateTime.now().subtract(const Duration(days: 28));
  DateTime _toDate = DateTime.now();
  bool _loading = true;
  List<dynamic> _cards = [];

  @override
  void initState() {
    super.initState();
    _loadCards();
  }

  String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadCards() async {
    setState(() => _loading = true);
    try {
      final q = Uri.encodeQueryComponent(_searchCtrl.text.trim());
      final res = await ApiClient.get('/stock-cards?from=${_fmt(_fromDate)}&to=${_fmt(_toDate)}&search=$q');
      if (res['success'] == true) {
        setState(() => _cards = res['data'] as List<dynamic>);
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pick(bool isFrom) async {
    final p = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2035),
    );
    if (p != null) {
      setState(() => isFrom ? _fromDate = p : _toDate = p);
      _loadCards();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(true),
                      icon: const Icon(Icons.calendar_today, size: 15),
                      label: Text('Dari: ${_fmt(_fromDate)}', style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(false),
                      icon: const Icon(Icons.calendar_today, size: 15),
                      label: Text('Sampai: ${_fmt(_toDate)}', style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onSubmitted: (_) => _loadCards(),
                      decoration: InputDecoration(
                        hintText: 'Cari obat untuk kartu stok...',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _loadCards, child: const Text('Cari')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadCards,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _cards.isEmpty
                    ? const Center(child: Text('Tidak ada data kartu stok.'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: _cards.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final c = _cards[i] as Map<String, dynamic>;
                          final rows = (c['rows'] as List<dynamic>? ?? []);
                          return Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Center(
                                    child: Text('KARTU STOK', style: TextStyle(fontWeight: FontWeight.bold, decoration: TextDecoration.underline)),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('Nama Barang : ${c['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text('Kemasan     : ${c['unit']} (${c['category']})', style: const TextStyle(fontSize: 12)),
                                  const Divider(),
                                  Table(
                                    border: TableBorder.all(color: Colors.grey.shade400),
                                    columnWidths: const {
                                      0: FlexColumnWidth(2.2),
                                      1: FlexColumnWidth(2.4),
                                      2: FlexColumnWidth(1.3),
                                      3: FlexColumnWidth(1.3),
                                      4: FlexColumnWidth(1.5),
                                    },
                                    children: [
                                      TableRow(
                                        decoration: BoxDecoration(color: Colors.grey.shade100),
                                        children: const [
                                          Padding(padding: EdgeInsets.all(4), child: Text('Tgl', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center)),
                                          Padding(padding: EdgeInsets.all(4), child: Text('Keterangan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center)),
                                          Padding(padding: EdgeInsets.all(4), child: Text('Masuk', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center)),
                                          Padding(padding: EdgeInsets.all(4), child: Text('Keluar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center)),
                                          Padding(padding: EdgeInsets.all(4), child: Text('Sisa', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center)),
                                        ],
                                      ),
                                      TableRow(children: [
                                        Padding(padding: const EdgeInsets.all(4), child: Text(_fmt(_fromDate).substring(5), style: const TextStyle(fontSize: 11), textAlign: TextAlign.center)),
                                        const Padding(padding: EdgeInsets.all(4), child: Text('Saldo Awal', style: TextStyle(fontSize: 11))),
                                        const Padding(padding: EdgeInsets.all(4), child: Text('-', style: TextStyle(fontSize: 11), textAlign: TextAlign.center)),
                                        const Padding(padding: EdgeInsets.all(4), child: Text('-', style: TextStyle(fontSize: 11), textAlign: TextAlign.center)),
                                        Padding(padding: const EdgeInsets.all(4), child: Text('${c['opening_stock']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.right)),
                                      ]),
                                      ...rows.map((r) => TableRow(children: [
                                            Padding(padding: const EdgeInsets.all(4), child: Text('${r['tgl']}', style: const TextStyle(fontSize: 11), textAlign: TextAlign.center)),
                                            Padding(padding: const EdgeInsets.all(4), child: Text('${r['keterangan']}', style: const TextStyle(fontSize: 11))),
                                            Padding(padding: const EdgeInsets.all(4), child: Text((r['masuk'] ?? 0) > 0 ? '${r['masuk']}' : '-', style: const TextStyle(fontSize: 11), textAlign: TextAlign.right)),
                                            Padding(padding: const EdgeInsets.all(4), child: Text((r['keluar'] ?? 0) > 0 ? '${r['keluar']}' : '-', style: const TextStyle(fontSize: 11), textAlign: TextAlign.right)),
                                            Padding(padding: const EdgeInsets.all(4), child: Text('${r['sisa']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.right)),
                                          ])),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }
}
