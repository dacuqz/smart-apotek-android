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

  Future<void> _showCreatePoDialog() async {
    if (_suppliers.isEmpty) {
      _snack('Belum ada data distributor.', err: true);
      return;
    }

    int? supplierId = _suppliers.first['id'] as int;
    String channel = 'general';
    final notesCtrl = TextEditingController();
    final drugSearchCtrl = TextEditingController();
    List<dynamic> drugResults = [];
    final List<Map<String, dynamic>> poItems = [];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Buat Surat Pesanan (PO)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<int>(
                    value: supplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Distributor *', border: OutlineInputBorder(), isDense: true),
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
                    onSelectionChanged: (s) => setD(() {
                      channel = s.first;
                      poItems.clear();
                      drugResults = [];
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: drugSearchCtrl,
                          decoration: const InputDecoration(hintText: 'Cari obat utk dipesan...', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonal(
                        onPressed: () async {
                          final q = Uri.encodeQueryComponent(drugSearchCtrl.text.trim());
                          final res = await ApiClient.get('/drugs?channel=$channel&search=$q');
                          if (res['success'] == true) {
                            setD(() => drugResults = (res['data'] as List<dynamic>).take(8).toList());
                          }
                        },
                        child: const Text('Cari'),
                      ),
                    ],
                  ),
                  if (drugResults.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ...drugResults.map((d) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${d['name']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          subtitle: Text('Stok: ${d['total_stock']} ${d['unit']}', style: const TextStyle(fontSize: 11)),
                          trailing: const Icon(Icons.add_circle, color: Color(0xFF0F766E)),
                          onTap: () {
                            setD(() {
                              final idx = poItems.indexWhere((x) => x['drug_id'] == d['id']);
                              if (idx >= 0) {
                                poItems[idx]['qty_ordered']++;
                              } else {
                                poItems.add({'drug_id': d['id'], 'name': d['name'], 'unit': d['unit'], 'qty_ordered': 10});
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
                      return Row(
                        children: [
                          Expanded(child: Text('${it['name']}', style: const TextStyle(fontSize: 12))),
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
                      );
                    }),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Catatan PO (Opsional)', border: OutlineInputBorder(), isDense: true),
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
                final res = await ApiClient.post('/purchases', {
                  'supplier_id': supplierId,
                  'stock_channel': channel,
                  'order_date': DateTime.now().toIso8601String().substring(0, 10),
                  'notes': notesCtrl.text.trim(),
                  'items': poItems.map((e) => {'drug_id': e['drug_id'], 'qty_ordered': e['qty_ordered']}).toList(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'PO tersimpan', err: res['success'] != true);
                _loadOrders();
              },
              child: const Text('Buat PO'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReceiveDialog(Map<String, dynamic> po) async {
    final invCtrl = TextEditingController();
    final ppnCtrl = TextEditingController(text: '11');
    final creditDaysCtrl = TextEditingController(text: '30');
    String paymentStatus = 'paid';

    final rawItems = (po['items'] as List<dynamic>? ?? []);
    final itemForms = rawItems.map((it) {
      return {
        'id': it['id'],
        'name': it['drug_name'],
        'batch': TextEditingController(text: 'B-${DateTime.now().month}${DateTime.now().day}'),
        'ed': TextEditingController(text: DateTime.now().add(const Duration(days: 730)).toIso8601String().substring(0, 10)),
        'qty': TextEditingController(text: '${it['qty_ordered']}'),
        'price': TextEditingController(text: '${(it['buy_price'] as num?)?.round() ?? 0}'),
        'disc': TextEditingController(text: '0'),
      };
    }).toList();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Terima Barang: ${po['po_number']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: invCtrl,
                    decoration: const InputDecoration(labelText: 'Nomor Faktur Distributor', border: OutlineInputBorder(), isDense: true),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: ppnCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'PPN (%)', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: paymentStatus,
                          decoration: const InputDecoration(labelText: 'Pembayaran', border: OutlineInputBorder(), isDense: true),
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
                      decoration: const InputDecoration(labelText: 'Jatuh Tempo (Hari)', border: OutlineInputBorder(), isDense: true),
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
                              Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: f['batch'] as TextEditingController, decoration: const InputDecoration(labelText: 'Batch', isDense: true, border: OutlineInputBorder()))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['ed'] as TextEditingController, decoration: const InputDecoration(labelText: 'ED (YYYY-MM-DD)', isDense: true, border: OutlineInputBorder()))),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: f['qty'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty', isDense: true, border: OutlineInputBorder()))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['price'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga Beli', isDense: true, border: OutlineInputBorder()))),
                                  const SizedBox(width: 6),
                                  Expanded(child: TextField(controller: f['disc'] as TextEditingController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Disc %', isDense: true, border: OutlineInputBorder()))),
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
                final res = await ApiClient.post('/purchases/${po['id']}/receive', {
                  'invoice_number': invCtrl.text.trim(),
                  'received_date': DateTime.now().toIso8601String().substring(0, 10),
                  'ppn_percent': double.tryParse(ppnCtrl.text) ?? 0,
                  'payment_status': paymentStatus,
                  'credit_days': paymentStatus == 'credit' ? (int.tryParse(creditDaysCtrl.text) ?? 30) : null,
                  'items': itemForms.map((f) => {
                    'id': f['id'],
                    'batch_number': (f['batch'] as TextEditingController).text.trim(),
                    'expired_date': (f['ed'] as TextEditingController).text.trim(),
                    'qty_received': int.tryParse((f['qty'] as TextEditingController).text) ?? 0,
                    'buy_price': double.tryParse((f['price'] as TextEditingController).text) ?? 0,
                    'discount_percent': double.tryParse((f['disc'] as TextEditingController).text) ?? 0,
                  }).toList(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(res['message'] ?? 'Penerimaan diproses', err: res['success'] != true);
                _loadOrders();
              },
              child: const Text('Konfirmasi Terima'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreatePoDialog,
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Buat PO'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                for (final opt in [['', 'Semua PO'], ['ordered', 'Dipesan'], ['received', 'Diterima']])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(opt[1], style: const TextStyle(fontSize: 12)),
                      selected: _statusFilter == opt[0],
                      onSelected: (_) {
                        setState(() => _statusFilter = opt[0]);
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
                      ? const Center(child: Text('Belum ada Surat Pesanan (PO).'))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 80),
                          itemCount: _orders.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final po = _orders[i] as Map<String, dynamic>;
                            final isReceived = po['status'] == 'received';
                            final items = (po['items'] as List<dynamic>? ?? []);
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ExpansionTile(
                                title: Text('${po['po_number']} • ${po['supplier_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                subtitle: Text(
                                  '${po['order_date']} • ${po['stock_channel'] == 'prb' ? 'PRB' : 'Umum'} • ${items.length} item',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      isReceived ? 'DITERIMA' : 'DIPESAN',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isReceived ? Colors.green.shade700 : Colors.amber.shade800),
                                    ),
                                    if (isReceived) Text(formatRp(po['total_amount']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ...items.map((it) => Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 2),
                                              child: Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  Expanded(child: Text('${it['drug_name']}', style: const TextStyle(fontSize: 12))),
                                                  Text('Pesan: ${it['qty_ordered']} ${it['unit']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                                ],
                                              ),
                                            )),
                                        if (!isReceived) ...[
                                          const SizedBox(height: 10),
                                          SizedBox(
                                            width: double.infinity,
                                            child: FilledButton.icon(
                                              onPressed: () => _showReceiveDialog(po),
                                              icon: const Icon(Icons.inventory_rounded, size: 18),
                                              label: const Text('Terima Barang & Masuk Batch'),
                                            ),
                                          ),
                                        ],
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
