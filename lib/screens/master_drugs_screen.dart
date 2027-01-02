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
  List<String> _makers = [];
  List<String> _dosageForms = [];
  List<String> _drugClasses = [];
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
          _makers = List<String>.from(meta['makers'] ?? []);
          _dosageForms = List<String>.from(meta['dosage_forms'] ?? []);
          _drugClasses = List<String>.from(meta['drug_classes'] ?? []);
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

  Future<void> _showDrugFormDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final barcodeCtrl = TextEditingController(text: existing?['barcode']?.toString() ?? '');
    final buyCtrl = TextEditingController(text: '${(existing?['buy_price'] as num?)?.round() ?? 0}');
    final sellCtrl = TextEditingController(text: '${(existing?['sell_price'] as num?)?.round() ?? 0}');
    final reasonCtrl = TextEditingController();

    String channel = (existing?['stock_channel']?.toString() == 'prb') ? 'prb' : 'general';
    String category = (existing?['category']?.toString() ?? '');
    if (category.isEmpty || category == '-') {
      category = _categories.isNotEmpty ? _categories.first : 'Umum';
    }
    String unit = (existing?['unit']?.toString() ?? '');
    if (unit.isEmpty) {
      unit = _units.isNotEmpty ? _units.first : 'Strip';
    }
    String maker = existing?['maker']?.toString() ?? '';
    String dosageForm = existing?['dosage_form']?.toString() ?? '';
    String drugClass = existing?['drug_class']?.toString() ?? '';
    int? supplierId = existing?['supplier_id'] as int?;

    final catList = {..._categories, category}.where((e) => e.isNotEmpty).toList()..sort();
    final unitList = {..._units, unit}.where((e) => e.isNotEmpty).toList()..sort();
    final makerList = {..._makers, if (maker.isNotEmpty) maker}.toList()..sort();
    final formList = {..._dosageForms, if (dosageForm.isNotEmpty) dosageForm}.toList()..sort();
    final classList = {..._drugClasses, if (drugClass.isNotEmpty) drugClass}.toList()..sort();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isEdit ? 'Edit Obat: ${existing['name']}' : 'Tambah Obat Baru', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: channel,
                    decoration: const InputDecoration(labelText: 'Jalur Stok Default', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'general', child: Text('Stok Umum')),
                      DropdownMenuItem(value: 'prb', child: Text('Khusus PRB (BPJS)')),
                    ],
                    onChanged: (v) => setD(() => channel = v ?? 'general'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Obat *', isDense: true),
                  ),
                  if (!isEdit) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: barcodeCtrl,
                      decoration: const InputDecoration(labelText: 'Kode / Barcode (Opsional)', isDense: true),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: maker.isEmpty ? '' : maker,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Maker / Pabrikan', isDense: true),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('-- Tanpa Maker --')),
                      ...makerList.map((m) => DropdownMenuItem(value: m, child: Text(m))),
                    ],
                    onChanged: (v) => setD(() => maker = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: dosageForm.isEmpty ? '' : dosageForm,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Sediaan', isDense: true),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('-')),
                            ...formList.map((f) => DropdownMenuItem(value: f, child: Text(f))),
                          ],
                          onChanged: (v) => setD(() => dosageForm = v ?? ''),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: drugClass.isEmpty ? '' : drugClass,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Golongan', isDense: true),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('-')),
                            ...classList.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                          ],
                          onChanged: (v) => setD(() => drugClass = v ?? ''),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: category,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Kategori *', isDense: true),
                          items: catList.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                          onChanged: (v) => setD(() => category = v ?? category),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: unit,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Satuan *', isDense: true),
                          items: unitList.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                          onChanged: (v) => setD(() => unit = v ?? unit),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: supplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Distributor', isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('-- Tanpa Distributor --')),
                      ..._suppliers.map((s) => DropdownMenuItem<int?>(value: s['id'] as int, child: Text('${s['name']}'))),
                    ],
                    onChanged: (v) => setD(() => supplierId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: buyCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Harga Beli', isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: sellCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Harga Jual *', isDense: true),
                        ),
                      ),
                    ],
                  ),
                  if (isEdit) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(labelText: 'Alasan Perubahan Harga (Opsional)', isDense: true),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final body = {
                  'name': nameCtrl.text.trim(),
                  'barcode': barcodeCtrl.text.trim(),
                  'stock_channel': channel,
                  'category': category,
                  'unit': unit,
                  'maker': maker,
                  'dosage_form': dosageForm,
                  'drug_class': drugClass,
                  'supplier_id': supplierId,
                  'buy_price': double.tryParse(buyCtrl.text) ?? 0,
                  'sell_price': double.tryParse(sellCtrl.text) ?? 0,
                  'price_reason': reasonCtrl.text.trim(),
                };
                final res = isEdit
                    ? await ApiClient.post('/drugs/${existing['id']}/update', body)
                    : await ApiClient.post('/drugs', body);
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Tersimpan', err: res['success'] != true);
                _loadMetaAndDrugs();
              },
              child: Text(isEdit ? 'Simpan Perubahan' : 'Simpan Obat'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddBatchDialog(Map<String, dynamic> drug) async {
    final batchCtrl = TextEditingController();
    final edCtrl = TextEditingController(
      text: DateTime.now().add(const Duration(days: 365)).toIso8601String().substring(0, 10),
    );
    final qtyCtrl = TextEditingController(text: '10');
    final buyCtrl = TextEditingController(text: '${(drug['buy_price'] as num?)?.round() ?? 0}');
    String batchChannel = (drug['stock_channel']?.toString() == 'prb') ? 'prb' : 'general';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('+ Batch: ${drug['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: batchChannel,
                  decoration: const InputDecoration(labelText: 'Jalur Stok Batch *', isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'general', child: Text('Stok Umum')),
                    DropdownMenuItem(value: 'prb', child: Text('Stok PRB (BPJS)')),
                  ],
                  onChanged: (v) => setD(() => batchChannel = v ?? 'general'),
                ),
                const SizedBox(height: 10),
                TextField(controller: batchCtrl, decoration: const InputDecoration(labelText: 'Nomor Batch *', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: edCtrl, decoration: const InputDecoration(labelText: 'Expired Date (YYYY-MM-DD) *', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Qty (${drug['unit']}) *', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: buyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga Beli / Satuan *', isDense: true)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                if (batchCtrl.text.trim().isEmpty) return;
                final res = await ApiClient.post('/drugs/${drug['id']}/batches', {
                  'stock_channel': batchChannel,
                  'batch_number': batchCtrl.text.trim(),
                  'expired_date': edCtrl.text.trim(),
                  'stock_qty': int.tryParse(qtyCtrl.text) ?? 0,
                  'buy_price': double.tryParse(buyCtrl.text) ?? 0,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Batch ditambahkan', err: res['success'] != true);
                _loadDrugs();
              },
              child: const Text('Simpan Batch'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTransferChannelDialog(Map<String, dynamic> drug) async {
    final batches = (drug['batches'] as List<dynamic>? ?? [])
        .where((b) => ((b['stock_qty'] as num?) ?? 0) > 0)
        .toList();
    if (batches.isEmpty) {
      _snack('Tidak ada batch dengan stok > 0 untuk ditransfer.', err: true);
      return;
    }

    int selectedBatchId = batches.first['id'] as int;
    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final selBatch = batches.firstWhere((b) => b['id'] == selectedBatchId, orElse: () => batches.first);
          final fromCh = selBatch['stock_channel'] == 'prb' ? 'PRB' : 'Umum';
          final toCh = selBatch['stock_channel'] == 'prb' ? 'Umum' : 'PRB';
          return AlertDialog(
            title: Text('Transfer Jalur: ${drug['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pindahkan stok dari jalur $fromCh ke jalur $toCh (tercatat di Kartu Stok).', style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: selectedBatchId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pilih Batch Sumber *', isDense: true),
                    items: batches.map<DropdownMenuItem<int>>((b) {
                      final chLbl = b['stock_channel'] == 'prb' ? 'PRB' : 'Umum';
                      return DropdownMenuItem(
                        value: b['id'] as int,
                        child: Text('[$chLbl] ${b['batch_number']} | ED ${b['expired_date']} | Stok: ${b['stock_qty']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                      );
                    }).toList(),
                    onChanged: (v) => setD(() => selectedBatchId = v ?? selectedBatchId),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: 'Qty Transfer (${drug['unit']}) — Maks ${selBatch['stock_qty']} *', isDense: true),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Alasan Transfer (Opsional)', hintText: 'Contoh: Stok Umum habis', isDense: true),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
              FilledButton(
                onPressed: () async {
                  final qty = int.tryParse(qtyCtrl.text) ?? 0;
                  if (qty <= 0) return;
                  final res = await ApiClient.post('/drugs/${drug['id']}/transfer-channel', {
                    'source_batch_id': selectedBatchId,
                    'qty': qty,
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _snack(res['message'] ?? 'Transfer selesai', err: res['success'] != true);
                  _loadDrugs();
                },
                child: Text('Transfer ke $toCh'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showDeleteDrugDialog(Map<String, dynamic> drug) async {
    final confirmCtrl = TextEditingController();
    bool canDelete = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red),
              SizedBox(width: 8),
              Expanded(child: Text('Konfirmasi Ganda Hapus Obat', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Anda akan menghapus permanen:\n• ${drug['name']}\n• Sisa Stok: ${drug['total_stock']} ${drug['unit']}', style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 12),
              const Text('Ketik HAPUS untuk mengonfirmasi:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              TextField(
                controller: confirmCtrl,
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => setD(() => canDelete = v.trim().toUpperCase() == 'HAPUS'),
                decoration: const InputDecoration(hintText: 'Ketik HAPUS', isDense: true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: !canDelete
                  ? null
                  : () async {
                      final res = await ApiClient.delete('/drugs/${drug['id']}');
                      if (ctx.mounted) Navigator.pop(ctx);
                      _snack(res['message'] ?? 'Obat dihapus', err: res['success'] != true);
                      _loadDrugs();
                    },
              child: const Text('Hapus Permanen'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTierDialog(Map<String, dynamic> drug) async {
    final labelCtrl = TextEditingController(text: 'Grosir');
    final minQtyCtrl = TextEditingController(text: '10');
    final priceCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Harga Bertingkat: ${drug['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Nama Tingkat (Box/Lusin/Grosir)', isDense: true)),
            const SizedBox(height: 10),
            TextField(controller: minQtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimal Qty (>=2)', isDense: true)),
            const SizedBox(height: 10),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Harga / ${drug['unit']}', isDense: true)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final res = await ApiClient.post('/drugs/${drug['id']}/tiers', {
                'label': labelCtrl.text.trim(),
                'min_qty': int.tryParse(minQtyCtrl.text) ?? 2,
                'price': double.tryParse(priceCtrl.text) ?? 0,
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _snack(res['message'] ?? 'Harga tersimpan', err: res['success'] != true);
              _loadDrugs();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showDrugFormDialog(),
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
                          hintText: 'Cari nama / maker / kode obat...',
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
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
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
                                            '• [${b['stock_channel'] == 'prb' ? 'PRB' : 'Umum'}] ${b['batch_number']} | ED: ${b['expired_date']} | Stok: ${b['stock_qty']} ${d['unit']}',
                                            style: const TextStyle(fontSize: 12),
                                          )),
                                        ],
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () => _showDrugFormDialog(existing: d),
                                              icon: const Icon(Icons.edit_outlined, size: 15),
                                              label: const Text('Edit', style: TextStyle(fontSize: 12)),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => _showAddBatchDialog(d),
                                              icon: const Icon(Icons.add_box_outlined, size: 15),
                                              label: const Text('+ Batch', style: TextStyle(fontSize: 12)),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => _showTransferChannelDialog(d),
                                              icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                                              label: const Text('Transfer Jalur', style: TextStyle(fontSize: 12)),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => _showTierDialog(d),
                                              icon: const Icon(Icons.layers_outlined, size: 15),
                                              label: Text('Grosir (${tiers.length})', style: const TextStyle(fontSize: 12)),
                                            ),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: Colors.red.shade400,
                                                side: BorderSide(color: Colors.red.shade400),
                                              ),
                                              onPressed: () => _showDeleteDrugDialog(d),
                                              icon: const Icon(Icons.delete_outline, size: 15),
                                              label: const Text('Hapus', style: TextStyle(fontSize: 12)),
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
