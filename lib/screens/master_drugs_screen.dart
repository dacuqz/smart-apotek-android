import 'package:flutter/material.dart';
import '../main.dart';
import 'pos_screen.dart';

class MasterDrugsScreen extends StatefulWidget {
  const MasterDrugsScreen({super.key});

  @override
  State<MasterDrugsScreen> createState() => _MasterDrugsScreenState();
}

class _MasterDrugsScreenState extends State<MasterDrugsScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  int _page = 1;
  bool _hasMore = true;
  bool _loadingMore = false;
  String _channel = '';
  String _category = '';
  String _supplierId = '';

  bool _loading = true;
  List<dynamic> _drugs = [];
  Map<String, dynamic> _summary = {};
  List<String> _categories = [];
  List<String> _units = [];
  List<dynamic> _suppliers = [];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _loadMetaAndDrugs();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 300 &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      _loadDrugs(loadMore: true);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMetaAndDrugs() async {
    try {
      final meta = await ApiClient.get('/drugs/meta');
      if (meta['success'] == true) {
        setState(() {
          _categories = List<String>.from(meta['categories'] ?? []);
          _units = List<String>.from(meta['units'] ?? []);
          _suppliers = (meta['suppliers'] as List<dynamic>? ?? []);
        });
      }
    } catch (_) {}
    await _loadDrugs();
  }

  Future<void> _loadDrugs({bool loadMore = false}) async {
    if (loadMore) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _page = 1;
        _hasMore = true;
      });
    }
    try {
      final nextPage = loadMore ? _page + 1 : 1;
      final q = Uri.encodeQueryComponent(_searchCtrl.text.trim());
      final cat = Uri.encodeQueryComponent(_category);
      final res = await ApiClient.get(
        '/drugs?search=$q&channel=$_channel&category=$cat&supplier_id=$_supplierId&page=$nextPage&per_page=50',
      );
      if (res['success'] == true) {
        final list = res['data'] as List<dynamic>;
        final pag = res['pagination'] as Map<String, dynamic>?;
        setState(() {
          if (loadMore) {
            _drugs.addAll(list);
          } else {
            _drugs = list;
          }
          _page = nextPage;
          _hasMore = pag != null ? (pag['has_more'] == true) : false;
          _summary = (res['summary'] as Map<String, dynamic>?) ?? {};
        });
      }
    } catch (_) {
      _snack('Gagal memuat master obat.', err: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _scanSearch() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code != null && code.trim().isNotEmpty) {
      _searchCtrl.text = code.trim();
      _loadDrugs();
    }
  }

  void _snack(String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: err ? Colors.red.shade700 : const Color(0xFF0F766E)),
    );
  }

  Future<void> _showAddDrugDialog() async {
    final nameCtrl = TextEditingController();
    final barcodeCtrl = TextEditingController();
    final buyCtrl = TextEditingController(text: '0');
    final sellCtrl = TextEditingController();
    String channel = 'general';
    String category = _categories.isNotEmpty ? _categories.first : 'Umum';
    String unit = _units.isNotEmpty ? _units.first : 'Pcs';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tambah Obat Baru', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: channel,
                  decoration: const InputDecoration(labelText: 'Jalur Stok', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'general', child: Text('Stok Umum')),
                    DropdownMenuItem(value: 'prb', child: Text('Khusus PRB (BPJS)')),
                  ],
                  onChanged: (v) => setD(() => channel = v ?? 'general'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Obat *', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: barcodeCtrl,
                  decoration: const InputDecoration(labelText: 'Barcode (Opsional)', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _categories.contains(category) ? category : null,
                  decoration: const InputDecoration(labelText: 'Kategori *', border: OutlineInputBorder(), isDense: true),
                  items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setD(() => category = v ?? 'Umum'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _units.contains(unit) ? unit : null,
                  decoration: const InputDecoration(labelText: 'Satuan *', border: OutlineInputBorder(), isDense: true),
                  items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setD(() => unit = v ?? 'Pcs'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: buyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Harga Beli (Rp)', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sellCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Harga Jual Eceran *', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || sellCtrl.text.trim().isEmpty) return;
                final res = await ApiClient.post('/drugs', {
                  'stock_channel': channel,
                  'name': nameCtrl.text.trim(),
                  'barcode': barcodeCtrl.text.trim(),
                  'category': category,
                  'unit': unit,
                  'buy_price': double.tryParse(buyCtrl.text) ?? 0,
                  'sell_price': double.tryParse(sellCtrl.text) ?? 0,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Selesai', err: res['success'] != true);
                _loadDrugs();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddBatchDialog(Map<String, dynamic> drug) async {
    final batchCtrl = TextEditingController();
    final qtyCtrl = TextEditingController();
    final buyCtrl = TextEditingController(text: '${(drug['buy_price'] as num?)?.round() ?? 0}');
    DateTime ed = DateTime.now().add(const Duration(days: 365));

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('+ Batch: ${drug['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: batchCtrl,
                decoration: const InputDecoration(labelText: 'Nomor Batch *', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final p = await showDatePicker(context: ctx, initialDate: ed, firstDate: DateTime.now(), lastDate: DateTime(2040));
                  if (p != null) setD(() => ed = p);
                },
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text('ED: ${ed.toIso8601String().substring(0, 10)}'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Qty Masuk (${drug['unit']}) *', border: const OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: buyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga Modal (Rp) *', border: OutlineInputBorder(), isDense: true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final res = await ApiClient.post('/drugs/${drug['id']}/batches', {
                  'batch_number': batchCtrl.text.trim(),
                  'expired_date': ed.toIso8601String().substring(0, 10),
                  'stock_qty': int.tryParse(qtyCtrl.text) ?? 0,
                  'buy_price': double.tryParse(buyCtrl.text) ?? 0,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Selesai', err: res['success'] != true);
                _loadDrugs();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTierDialog(Map<String, dynamic> drug) async {
    final labelCtrl = TextEditingController();
    final minCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final tiers = (drug['price_tiers'] as List<dynamic>? ?? []);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Harga Bertingkat: ${drug['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Eceran (1+): ${formatRp(drug['sell_price'])} / ${drug['unit']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...tiers.map((t) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${t['label']} (≥${t['min_qty']})'),
                    subtitle: Text('${formatRp(t['price'])} / ${drug['unit']}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                      onPressed: () async {
                        await ApiClient.post('/drug-tiers/${t['id']}/delete', {});
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadDrugs();
                      },
                    ),
                  )),
              const Divider(),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Nama Tingkat (mis: Lusin, Box)', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minimal Beli (≥2)', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Harga / ${drug['unit']}', border: const OutlineInputBorder(), isDense: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
          FilledButton(
            onPressed: () async {
              final res = await ApiClient.post('/drugs/${drug['id']}/tiers', {
                'label': labelCtrl.text.trim(),
                'min_qty': int.tryParse(minCtrl.text) ?? 2,
                'price': double.tryParse(priceCtrl.text) ?? 0,
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _snack(res['message'] ?? 'Tersimpan', err: res['success'] != true);
              _loadDrugs();
            },
            child: const Text('+ Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddDrugDialog,
        icon: const Icon(Icons.add),
        label: const Text('Obat Baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onSubmitted: (_) => _loadDrugs(),
                        decoration: InputDecoration(
                          hintText: 'Cari nama / kode obat...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _scanSearch,
                      icon: const Icon(Icons.qr_code_scanner, size: 18),
                      label: const Text('Scan'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final ch in [['', 'Semua Jalur'], ['general', 'Umum'], ['prb', 'PRB']])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(ch[1], style: const TextStyle(fontSize: 12)),
                            selected: _channel == ch[0],
                            onSelected: (_) {
                              setState(() => _channel = ch[0]);
                              _loadDrugs();
                            },
                          ),
                        ),
                      if (_categories.isNotEmpty)
                        DropdownButton<String>(
                          value: _category.isEmpty ? null : _category,
                          hint: const Text('Kategori', style: TextStyle(fontSize: 12)),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('Semua Kategori', style: TextStyle(fontSize: 12))),
                            ..._categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))),
                          ],
                          onChanged: (v) {
                            setState(() => _category = v ?? '');
                            _loadDrugs();
                          },
                        ),
                      const SizedBox(width: 8),
                      if (_suppliers.isNotEmpty)
                        DropdownButton<String>(
                          value: _supplierId.isEmpty ? null : _supplierId,
                          hint: const Text('Distributor', style: TextStyle(fontSize: 12)),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('Semua Distributor', style: TextStyle(fontSize: 12))),
                            ..._suppliers.map((s) => DropdownMenuItem(value: '${s['id']}', child: Text('${s['name']}', style: const TextStyle(fontSize: 12)))),
                          ],
                          onChanged: (v) {
                            setState(() => _supplierId = v ?? '');
                            _loadDrugs();
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(0.32)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Total: ${_summary['total_all'] ?? _drugs.length} Obat (Umum: ${_summary['total_general'] ?? '-'} | PRB: ${_summary['total_prb'] ?? '-'})',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                  ),
                  Text(
                    'Tampil: ${_drugs.length}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.secondary),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadDrugs,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _drugs.isEmpty
                      ? const Center(child: Text('Data obat tidak ditemukan.'))
                      : ListView.separated(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                          itemCount: _drugs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final d = _drugs[i] as Map<String, dynamic>;
                            final batches = (d['batches'] as List<dynamic>? ?? []);
                            final tiers = (d['price_tiers'] as List<dynamic>? ?? []);
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ExpansionTile(
                                title: Text(d['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                subtitle: Text(
                                  '${(d['maker'] ?? '').toString().isNotEmpty ? 'Maker: ${d['maker']} • ' : ''}${(d['dosage_form'] ?? '').toString().isNotEmpty ? '${d['dosage_form']} • ' : ''}${(d['drug_class'] ?? '').toString().isNotEmpty ? '${d['drug_class']} • ' : ''}${d['category']}\nJual: ${formatRp(d['sell_price'])} / ${d['unit']} • Stok: ${d['total_stock']} (Umum: ${d['general_stock'] ?? d['total_stock']} | PRB: ${d['prb_stock'] ?? 0})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (tiers.isNotEmpty)
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: tiers.map((t) => Chip(
                                              label: Text('${t['label']} ≥${t['min_qty']}: ${formatRp(t['price'])}', style: const TextStyle(fontSize: 11)),
                                              visualDensity: VisualDensity.compact,
                                            )).toList(),
                                          ),
                                        if (batches.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          const Text('Daftar Batch:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                          ...batches.map((b) => Text(
                                            '• ${b['batch_number']} | ED: ${b['expired_date']} | Stok: ${b['stock_qty']} ${d['unit']}',
                                            style: const TextStyle(fontSize: 12),
                                          )),
                                        ],
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () => _showAddBatchDialog(d),
                                              icon: const Icon(Icons.add_box_outlined, size: 16),
                                              label: const Text('+ Batch', style: TextStyle(fontSize: 12)),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton.icon(
                                              onPressed: () => _showTierDialog(d),
                                              icon: const Icon(Icons.layers_outlined, size: 16),
                                              label: Text('Grosir (${tiers.length})', style: const TextStyle(fontSize: 12)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
