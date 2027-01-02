import 'package:flutter/material.dart';
import '../main.dart';
import 'pos_screen.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  String _statusFilter = '';
  bool _loading = true;
  List<dynamic> _orders = [];
  List<dynamic> _suppliers = [];
  List<String> _units = [];

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/purchases?status=$_statusFilter');
      if (res['success'] == true) {
        setState(() {
          _orders = res['data'] as List<dynamic>;
          _suppliers = (res['suppliers'] as List<dynamic>? ?? []);
          _units = List<String>.from(res['units'] ?? []);
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: err ? Colors.red.shade700 : const Color(0xFF0F766E)),
    );
  }

  Future<void> _showCreateOrEditPoDialog({Map<String, dynamic>? existing}) async {
    if (_suppliers.isEmpty) {
      _snack('Belum ada data distributor.', err: true);
      return;
    }

    final isEdit = existing != null;
    int? supplierId = (existing?['supplier_id'] as int?) ?? (_suppliers.first['id'] as int);
    String channel = (existing?['stock_channel']?.toString() == 'prb') ? 'prb' : 'general';
    final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
    final drugSearchCtrl = TextEditingController();
    List<dynamic> drugResults = [];
    final List<Map<String, dynamic>> poItems = isEdit
        ? (existing['items'] as List<dynamic>? ?? [])
            .map((it) => {
                  'drug_id': it['drug_id'],
                  'name': it['drug_name'],
                  'unit': it['unit'] ?? '',
                  'order_unit': it['order_unit'] ?? it['unit'] ?? 'Strip',
                  'conversion_factor': (it['conversion_factor'] as int?) ?? 1,
                  'qty_ordered': (it['qty_ordered'] as int?) ?? 1,
                })
            .toList()
        : [];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          Future<void> searchDrugs(String query) async {
            final q = Uri.encodeQueryComponent(query.trim());
            final res = await ApiClient.get('/drugs?search=$q&per_page=15');
            if (res['success'] == true && ctx.mounted) {
              setD(() => drugResults = (res['data'] as List<dynamic>).take(10).toList());
            }
          }

          return AlertDialog(
            title: Text(isEdit ? 'Edit PO: ${existing['po_number']}' : 'Buat Surat Pesanan (PO)', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<int>(
                      value: supplierId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Distributor *', isDense: true),
                      items: _suppliers.map<DropdownMenuItem<int>>((s) => DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))).toList(),
                      onChanged: (v) => setD(() => supplierId = v),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'general', label: Text('Jalur Umum')),
                        ButtonSegment(value: 'prb', label: Text('Jalur PRB')),
                      ],
                      selected: {channel},
                      onSelectionChanged: (s) => setD(() => channel = s.first),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: drugSearchCtrl,
                            onChanged: (v) {
                              if (v.trim().length >= 2) searchDrugs(v);
                            },
                            onSubmitted: searchDrugs,
                            decoration: const InputDecoration(hintText: 'Ketik nama obat / maker...', prefixIcon: Icon(Icons.search, size: 18), isDense: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonal(
                          onPressed: () => searchDrugs(drugSearchCtrl.text),
                          child: const Text('Cari'),
                        ),
                      ],
                    ),
                    if (drugResults.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...drugResults.map((d) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${d['name']}${(d['maker'] ?? '').toString().isNotEmpty ? ' [${d['maker']}]' : ''}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            subtitle: Text('Stok: ${d['total_stock']} ${d['unit']}', style: const TextStyle(fontSize: 11)),
                            trailing: Icon(Icons.add_circle, color: Theme.of(ctx).colorScheme.primary),
                            onTap: () {
                              setD(() {
                                final idx = poItems.indexWhere((x) => x['drug_id'] == d['id']);
                                if (idx >= 0) {
                                  poItems[idx]['qty_ordered']++;
                                } else {
                                  poItems.add({
                                    'drug_id': d['id'],
                                    'name': d['name'],
                                    'unit': d['unit'] ?? 'Strip',
                                    'order_unit': d['unit'] ?? 'Strip',
                                    'conversion_factor': 1,
                                    'qty_ordered': 1,
                                  });
                                }
                              });
                            },
                          )),
                    ],
                    if (poItems.isNotEmpty) ...[
                      const Divider(),
                      const Text('Item Pesanan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ...List.generate(poItems.length, (i) {
                        final it = poItems[i];
                        final uOpts = {..._units, '${it['order_unit']}'}.where((e) => e.isNotEmpty).toList();
                        return Card(
                          margin: const EdgeInsets.only(top: 6),
                          color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text('${it['name']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                                    IconButton(
                                      icon: const Icon(Icons.remove, size: 18),
                                      onPressed: () => setD(() {
                                        if (it['qty_ordered'] > 1) {
                                          it['qty_ordered']--;
                                        } else {
                                          poItems.removeAt(i);
                                        }
                                      }),
                                    ),
                                    Text('${it['qty_ordered']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    IconButton(
                                      icon: const Icon(Icons.add, size: 18),
                                      onPressed: () => setD(() => it['qty_ordered']++),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButton<String>(
                                        value: '${it['order_unit']}',
                                        isExpanded: true,
                                        isDense: true,
                                        items: uOpts.map((u) => DropdownMenuItem(value: u, child: Text('Satuan: $u', style: const TextStyle(fontSize: 11)))).toList(),
                                        onChanged: (v) => setD(() => it['order_unit'] = v ?? it['order_unit']),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 86,
                                      child: TextFormField(
                                        initialValue: '${it['conversion_factor']}',
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(labelText: 'Isi', isDense: true),
                                        onChanged: (v) => it['conversion_factor'] = int.tryParse(v) ?? 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(labelText: 'Catatan PO (Opsional)', isDense: true),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
              FilledButton(
                onPressed: () async {
                  if (supplierId == null || poItems.isEmpty) return;
                  final payload = {
                    'supplier_id': supplierId,
                    'stock_channel': channel,
                    'order_date': isEdit ? (existing['order_date_iso'] ?? DateTime.now().toIso8601String().substring(0, 10)) : DateTime.now().toIso8601String().substring(0, 10),
                    'notes': notesCtrl.text.trim(),
                    'items': poItems.map((e) => {
                          'drug_id': e['drug_id'],
                          'order_unit': e['order_unit'],
                          'conversion_factor': e['conversion_factor'],
                          'qty_ordered': e['qty_ordered'],
                        }).toList(),
                  };
                  final res = isEdit
                      ? await ApiClient.post('/purchases/${existing['id']}/update', payload)
                      : await ApiClient.post('/purchases', payload);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _snack(res['message'] ?? 'PO tersimpan', err: res['success'] != true);
                  _loadOrders();
                },
                child: Text(isEdit ? 'Simpan PO' : 'Buat PO'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showReceiveOrEditInvoiceDialog(Map<String, dynamic> po, {bool isEditInvoice = false}) async {
    int? supplierId = (po['supplier_id'] as int?) ?? (_suppliers.isNotEmpty ? _suppliers.first['id'] as int : null);
    final invCtrl = TextEditingController(text: po['invoice_number']?.toString() ?? '');
    int ppnPercent = isEditInvoice ? ((po['ppn_percent'] as num?)?.round() ?? 11) : 11;
    if (![0, 11, 12].contains(ppnPercent)) ppnPercent = 11;
    final creditDaysCtrl = TextEditingController(text: '${po['credit_days'] ?? 30}');
    String paymentStatus = isEditInvoice && (po['payment_status']?.toString().isNotEmpty == true)
        ? po['payment_status'].toString()
        : 'paid';

    final rawItems = (po['items'] as List<dynamic>? ?? []);
    final itemForms = rawItems.map((it) {
      final conv = ((it['conversion_factor'] as num?)?.toInt() ?? 1).clamp(1, 10000);
      int genPacks = isEditInvoice
          ? (((it['qty_general'] as num?)?.toInt() ?? 0) / conv).round()
          : (po['stock_channel'] == 'prb' ? 0 : ((it['qty_ordered'] as num?)?.toInt() ?? 0));
      int prbPacks = isEditInvoice
          ? (((it['qty_prb'] as num?)?.toInt() ?? 0) / conv).round()
          : (po['stock_channel'] == 'prb' ? ((it['qty_ordered'] as num?)?.toInt() ?? 0) : 0);
      return {
        'id': it['id'],
        'name': it['drug_name'],
        'order_unit': it['order_unit'] ?? it['unit'] ?? '',
        'conv': TextEditingController(text: '$conv'),
        'batch': TextEditingController(text: (it['batch_number']?.toString().isNotEmpty == true) ? it['batch_number'].toString() : 'B-${DateTime.now().month}${DateTime.now().day}'),
        'ed': TextEditingController(text: (it['expired_date']?.toString().isNotEmpty == true) ? it['expired_date'].toString() : DateTime.now().add(const Duration(days: 730)).toIso8601String().substring(0, 10)),
        'qty_gen': TextEditingController(text: '$genPacks'),
        'qty_prb': TextEditingController(text: '$prbPacks'),
        'price': TextEditingController(text: '${(it['buy_price'] as num?)?.round() ?? 0}'),
        'disc': TextEditingController(text: '${(it['discount_percent'] as num?) ?? 0}'),
      };
    }).toList();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isEditInvoice ? 'Edit Faktur: ${po['po_number']}' : 'Terima Faktur: ${po['po_number']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isEditInvoice && _suppliers.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                      value: supplierId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Distributor', isDense: true),
                      items: _suppliers.map<DropdownMenuItem<int>>((s) => DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))).toList(),
                      onChanged: (v) => setD(() => supplierId = v),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: invCtrl,
                    decoration: const InputDecoration(labelText: 'Nomor Faktur Distributor', isDense: true),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: ppnPercent,
                          decoration: const InputDecoration(labelText: 'PPN (%)', isDense: true),
                          items: const [
                            DropdownMenuItem(value: 11, child: Text('PPN 11%')),
                            DropdownMenuItem(value: 12, child: Text('PPN 12%')),
                            DropdownMenuItem(value: 0, child: Text('Tanpa PPN (0%)')),
                          ],
                          onChanged: (v) => setD(() => ppnPercent = v ?? 11),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: paymentStatus,
                          decoration: const InputDecoration(labelText: 'Pembayaran', isDense: true),
                          items: const [
                            DropdownMenuItem(value: 'paid', child: Text('Tunai / Lunas')),
                            DropdownMenuItem(value: 'credit', child: Text('Kredit / Tempo')),
                            DropdownMenuItem(value: 'consignment', child: Text('Konsinyasi')),
                          ],
                          onChanged: (v) => setD(() => paymentStatus = v ?? 'paid'),
                        ),
                      ),
                    ],
                  ),
                  if (paymentStatus == 'credit') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: creditDaysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Jatuh Tempo (Hari)', isDense: true),
                    ),
                  ],
                  const Divider(height: 20),
                  ...itemForms.map((f) => Card(
                        color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${f['name']} (${f['order_unit']})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: f['batch'] as TextEditingController, decoration: const InputDecoration(labelText: 'Batch', isDense: true))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['ed'] as TextEditingController, decoration: const InputDecoration(labelText: 'ED (YYYY-MM-DD)', isDense: true))),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: f['qty_gen'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty Umum', isDense: true))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['qty_prb'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty PRB', isDense: true))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['conv'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Isi', isDense: true))),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: f['price'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga / Kemasan', isDense: true))),
                                  const SizedBox(width: 6),
                                  SizedBox(width: 78, child: TextField(controller: f['disc'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Disc %', isDense: true))),
                                ],
                              ),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final body = {
                  'supplier_id': supplierId,
                  'invoice_number': invCtrl.text.trim(),
                  'received_date': isEditInvoice ? (po['received_date_iso'] ?? DateTime.now().toIso8601String().substring(0, 10)) : DateTime.now().toIso8601String().substring(0, 10),
                  'ppn_percent': ppnPercent,
                  'payment_status': paymentStatus,
                  'credit_days': paymentStatus == 'credit' ? (int.tryParse(creditDaysCtrl.text) ?? 30) : null,
                  'items': itemForms.map((f) => {
                        'id': f['id'],
                        'batch_number': (f['batch'] as TextEditingController).text.trim(),
                        'expired_date': (f['ed'] as TextEditingController).text.trim(),
                        'qty_general': int.tryParse((f['qty_gen'] as TextEditingController).text) ?? 0,
                        'qty_prb': int.tryParse((f['qty_prb'] as TextEditingController).text) ?? 0,
                        'conversion_factor': int.tryParse((f['conv'] as TextEditingController).text) ?? 1,
                        'buy_price': double.tryParse((f['price'] as TextEditingController).text) ?? 0,
                        'discount_percent': double.tryParse((f['disc'] as TextEditingController).text) ?? 0,
                      }).toList(),
                };
                final res = isEditInvoice
                    ? await ApiClient.post('/purchases/${po['id']}/update', body)
                    : await ApiClient.post('/purchases/${po['id']}/receive', body);
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Faktur tersimpan', err: res['success'] != true);
                _loadOrders();
              },
              child: Text(isEditInvoice ? 'Simpan Faktur' : 'Konfirmasi Masuk'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeletePoDialog(Map<String, dynamic> po) async {
    final confirmCtrl = TextEditingController();
    bool canDelete = false;
    final isReceived = po['status'] == 'received';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Konfirmasi Ganda Hapus PO/Faktur', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isReceived
                    ? 'Faktur ${po['po_number']} sudah berstatus DITERIMA. Menghapus akan mengurangi stok batch terkait.'
                    : 'Hapus Surat Pesanan ${po['po_number']}?',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => setD(() => canDelete = v.trim().toUpperCase() == 'HAPUS'),
                decoration: const InputDecoration(labelText: 'Ketik HAPUS untuk konfirmasi', isDense: true),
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
                      final res = await ApiClient.delete('/purchases/${po['id']}');
                      if (ctx.mounted) Navigator.pop(ctx);
                      _snack(res['message'] ?? 'Dokumen dihapus', err: res['success'] != true);
                      _loadOrders();
                    },
              child: const Text('Hapus'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateOrEditPoDialog(),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Buat PO'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                for (final st in [['', 'Semua'], ['ordered', 'Dipesan'], ['received', 'Diterima']])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(st[1], style: const TextStyle(fontSize: 12)),
                      selected: _statusFilter == st[0],
                      onSelected: (_) {
                        setState(() => _statusFilter = st[0]);
                        _loadOrders();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadOrders,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _orders.isEmpty
                      ? const Center(child: Text('Belum ada data pemesanan (PO).'))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                          itemCount: _orders.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final po = _orders[i] as Map<String, dynamic>;
                            final isOrdered = po['status'] == 'ordered';
                            final isPaid = po['payment_status'] == 'paid';
                            final items = (po['items'] as List<dynamic>? ?? []);
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ExpansionTile(
                                title: Text('${po['po_number']} • ${po['supplier_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                                subtitle: Text(
                                  '${po['order_date']} • ${po['stock_channel'].toString().toUpperCase()} • ${isOrdered ? 'MENUNGGU FAKTUR' : 'DITERIMA (${po['payment_status'].toString().toUpperCase()}) • PPN ${(po['ppn_percent'] as num?)?.round() ?? 11}% • ${formatRp(po['total_amount'])}'}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ...items.map((it) => Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 2),
                                              child: Text(
                                                '• ${it['drug_name']} — Pesan: ${it['qty_ordered']} ${it['order_unit'] ?? it['unit']}${!isOrdered ? ' | Terima: ${it['qty_received']} (Umum: ${it['qty_general']} | PRB: ${it['qty_prb']})' : ''}',
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            )),
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            if (isOrdered)
                                              FilledButton.icon(
                                                onPressed: () => _showReceiveOrEditInvoiceDialog(po),
                                                icon: const Icon(Icons.inventory_rounded, size: 16),
                                                label: const Text('Input Faktur & Terima', style: TextStyle(fontSize: 12)),
                                              ),
                                            OutlinedButton.icon(
                                              onPressed: () => isOrdered
                                                  ? _showCreateOrEditPoDialog(existing: po)
                                                  : _showReceiveOrEditInvoiceDialog(po, isEditInvoice: true),
                                              icon: const Icon(Icons.edit_outlined, size: 15),
                                              label: Text(isOrdered ? 'Edit PO' : 'Edit Faktur', style: const TextStyle(fontSize: 12)),
                                            ),
                                            if (!isOrdered && !isPaid)
                                              FilledButton.tonalIcon(
                                                onPressed: () async {
                                                  final res = await ApiClient.post('/purchases/${po['id']}/pay', {
                                                    'paid_date': DateTime.now().toIso8601String().substring(0, 10),
                                                  });
                                                  _snack(res['message'] ?? 'Lunas', err: res['success'] != true);
                                                  _loadOrders();
                                                },
                                                icon: const Icon(Icons.check_circle_outline, size: 15),
                                                label: const Text('Lunasi', style: TextStyle(fontSize: 12)),
                                              ),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: Colors.red.shade400,
                                                side: BorderSide(color: Colors.red.shade400),
                                              ),
                                              onPressed: () => _showDeletePoDialog(po),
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
