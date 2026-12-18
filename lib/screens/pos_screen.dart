import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../main.dart';
import '../services/thermal_printer_service.dart';

String formatRp(num value) {
  final intVal = value.round();
  final str = intVal.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    if (i > 0 && (str.length - i) % 3 == 0) buf.write('.');
    buf.write(str[i]);
  }
  return '${intVal < 0 ? '-Rp ' : 'Rp '}$buf';
}

class _CartEntry {
  final Map<String, dynamic> drug;
  int qty;

  _CartEntry({required this.drug, this.qty = 1});

  int get maxStock => (drug['total_stock'] as num?)?.toInt() ?? 0;

  double get activePrice {
    final base = (drug['sell_price'] as num?)?.toDouble() ?? 0;
    final tiers = (drug['price_tiers'] as List<dynamic>? ?? []);
    double matchedPrice = base;
    int bestMin = 0;
    for (final t in tiers) {
      final minQty = (t['min_qty'] as num?)?.toInt() ?? 0;
      if (minQty <= qty && minQty > bestMin) {
        bestMin = minQty;
        matchedPrice = (t['price'] as num?)?.toDouble() ?? base;
      }
    }
    return matchedPrice;
  }

  String? get activeTierLabel {
    final tiers = (drug['price_tiers'] as List<dynamic>? ?? []);
    String? label;
    int bestMin = 0;
    for (final t in tiers) {
      final minQty = (t['min_qty'] as num?)?.toInt() ?? 0;
      if (minQty <= qty && minQty > bestMin) {
        bestMin = minQty;
        label = t['label']?.toString();
      }
    }
    return label;
  }

  double get subtotal => activePrice * qty;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchCtrl = TextEditingController();
  final _paidCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _paidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }
  final _picker = ImagePicker();

  String _patientType = 'Pasien Umum';
  String _clinicRxType = 'umum';
  int? _selectedPatientId;
  File? _prescriptionFile;

  bool _loadingDrugs = false;
  bool _submitting = false;

  List<dynamic> _drugs = [];
  List<dynamic> _patients = [];
  final List<_CartEntry> _cart = [];

  String get _requiredChannel => _patientType == 'Pasien PRB' ? 'prb' : 'general';
  bool get _isCashSale =>
      _patientType == 'Pasien Umum' ||
      (_patientType == 'Pasien Klinik' && _clinicRxType == 'umum');

  double get _grandTotal => _cart.fold(0, (sum, e) => sum + e.subtotal);
  int get _totalItems => _cart.fold(0, (sum, e) => sum + e.qty);

  @override
  void initState() {
    super.initState();
    _loadDrugs();
    _loadPatients();
  }

  Future<void> _loadDrugs({String? query}) async {
    setState(() => _loadingDrugs = true);
    final q = (query ?? _searchCtrl.text).trim();
    try {
      final res = await ApiClient.get(
        '/pos/drugs?channel=$_requiredChannel&search=${Uri.encodeQueryComponent(q)}',
      );
      if (res['success'] == true) {
        setState(() => _drugs = res['data'] as List<dynamic>);
      }
    } catch (_) {
      _showSnack('Gagal memuat katalog obat.', isError: true);
    } finally {
      if (mounted) setState(() => _loadingDrugs = false);
    }
  }

  Future<void> _loadPatients() async {
    try {
      final res = await ApiClient.get(
        '/pos/patients?patient_type=${Uri.encodeQueryComponent(_patientType)}',
      );
      if (res['success'] == true) {
        final list = res['data'] as List<dynamic>;
        setState(() {
          _patients = list;
          _selectedPatientId = null;
        });
      }
    } catch (_) {}
  }

  void _onPatientTypeChanged(String newType) {
    final oldChannel = _requiredChannel;
    setState(() {
      _patientType = newType;
      _clinicRxType = 'umum';
      _selectedPatientId = null;
      if (_requiredChannel != oldChannel) {
        _cart.clear();
      }
    });
    _loadPatients();
    _loadDrugs();
  }

  Future<void> _pickPrescription(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 1200,
      );
      if (picked != null) {
        setState(() => _prescriptionFile = File(picked.path));
      }
    } catch (e) {
      _showSnack('Gagal membuka kamera/galeri: $e', isError: true);
    }
  }

  Future<void> _scanBarcodeToCart() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || code.trim().isEmpty) return;

    try {
      final res = await ApiClient.get(
        '/pos/drugs?channel=$_requiredChannel&barcode=${Uri.encodeQueryComponent(code.trim())}',
      );
      final list = (res['data'] as List<dynamic>? ?? []);
      if (list.isEmpty) {
        _showSnack('Obat "$code" tidak ditemukan pada jalur ${_requiredChannel == 'prb' ? 'PRB' : 'Umum'}.', isError: true);
        return;
      }
      if (res['exact'] == true || list.length == 1) {
        _addToCart(list.first as Map<String, dynamic>);
      } else {
        setState(() {
          _searchCtrl.text = code.trim();
          _drugs = list;
        });
      }
    } catch (_) {
      _showSnack('Gagal memeriksa barcode.', isError: true);
    }
  }

  void _addToCart(Map<String, dynamic> drug) {
    final stock = (drug['total_stock'] as num?)?.toInt() ?? 0;
    if (stock <= 0) {
      _showSnack('Stok ${drug['name']} kosong.', isError: true);
      return;
    }

    final idx = _cart.indexWhere((c) => c.drug['id'] == drug['id']);
    setState(() {
      if (idx >= 0) {
        if (_cart[idx].qty < stock) {
          _cart[idx].qty++;
        } else {
          _showSnack('Jumlah melebihi stok tersedia ($stock).', isError: true);
        }
      } else {
        _cart.add(_CartEntry(drug: drug, qty: 1));
      }
    });
  }

  void _changeQty(int index, int delta) {
    setState(() {
      final item = _cart[index];
      final next = item.qty + delta;
      if (next <= 0) {
        _cart.removeAt(index);
      } else if (next <= item.maxStock) {
        item.qty = next;
      } else {
        _showSnack('Maksimal stok tersedia: ${item.maxStock}.', isError: true);
      }
    });
  }

  Future<void> _submitCheckout() async {
    if (_cart.isEmpty) {
      _showSnack('Keranjang masih kosong.', isError: true);
      return;
    }
    if (_patientType != 'Pasien Umum' && _selectedPatientId == null && _patients.isNotEmpty) {
      _showSnack('Pilih nama pasien terlebih dahulu.', isError: true);
      return;
    }

    double paid = 0;
    if (_isCashSale) {
      paid = double.tryParse(_paidCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (paid < _grandTotal) {
        _showSnack('Uang bayar kurang dari total tagihan (${formatRp(_grandTotal)}).', isError: true);
        return;
      }
    }

    setState(() => _submitting = true);
    try {
      final fields = <String, String>{
        'patient_type': _patientType,
        'paid_amount': '${paid.round()}',
        'notes': _notesCtrl.text.trim(),
      };
      if (_selectedPatientId != null) {
        fields['patient_id'] = '$_selectedPatientId';
      }
      if (_patientType == 'Pasien Klinik') {
        fields['clinic_prescription_type'] = _clinicRxType;
      }
      for (int i = 0; i < _cart.length; i++) {
        fields['items[$i][drug_id]'] = '${_cart[i].drug['id']}';
        fields['items[$i][qty]'] = '${_cart[i].qty}';
      }

      final res = await ApiClient.postMultipart(
        '/pos/checkout',
        fields,
        fileField: 'prescription',
        file: _prescriptionFile,
      );

      if (res['success'] == true && res['receipt'] != null) {
        final receipt = res['receipt'] as Map<String, dynamic>;
        setState(() {
          _cart.clear();
          _paidCtrl.clear();
          _notesCtrl.clear();
          _prescriptionFile = null;
        });
        _loadDrugs();
        if (mounted) _showReceiptDialog(receipt);
      } else {
        _showSnack(res['message'] ?? 'Transaksi gagal.', isError: true);
      }
    } catch (_) {
      _showSnack('Kesalahan jaringan saat memproses transaksi.', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showReceiptDialog(Map<String, dynamic> receipt) {
    final items = (receipt['items'] as List<dynamic>? ?? []);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF006CB5)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Nota ${receipt['invoice_number']}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tanggal : ${receipt['sale_date']}', style: const TextStyle(fontSize: 12)),
                Text('Pasien  : ${receipt['patient_name']} (${receipt['patient_type']})', style: const TextStyle(fontSize: 12)),
                if (receipt['has_prescription'] == true)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('Foto Resep: Tersimpan di server', style: TextStyle(fontSize: 11, color: Color(0xFF006CB5), fontWeight: FontWeight.bold)),
                  ),
                const Divider(height: 18),
                ...items.map((it) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${it['drug_name']}\n${it['qty']} ${it['unit']} x ${formatRp(it['sell_price'])}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Text(formatRp(it['subtotal']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                    )),
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(formatRp(receipt['total_amount']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF006CB5))),
                  ],
                ),
                if (receipt['billing_target'] == 'cash') ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Bayar Tunai', style: TextStyle(fontSize: 12)),
                      Text(formatRp(receipt['paid_amount']), style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kembalian', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      Text(formatRp(receipt['change_amount']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF006CB5))),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Chip(
                    label: Text(
                      receipt['billing_target'] == 'bpjs_prb' ? 'Tagihan BPJS PRB' : 'Tagihan Klinik JKN',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              final err = await ThermalPrinterService.printReceipt(receipt);
              if (mounted) {
                _showSnack(err ?? 'Struk sedang dicetak...', isError: err != null);
              }
            },
            icon: const Icon(Icons.print_rounded, size: 18),
            label: const Text('Cetak Struk'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Selesai'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFFE31E24) : const Color(0xFF006CB5),
      ),
    );
  }

  Widget _buildCatalogPanel() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (v) => _loadDrugs(query: v),
                  decoration: InputDecoration(
                    hintText: 'Cari obat (${_requiredChannel == 'prb' ? 'Jalur PRB' : 'Jalur Umum'})...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _scanBarcodeToCart,
                icon: const Icon(Icons.qr_code_scanner, size: 20),
                label: const Text('Scan'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingDrugs
              ? const Center(child: CircularProgressIndicator())
              : _drugs.isEmpty
                  ? const Center(child: Text('Obat tidak ditemukan / stok kosong.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: _drugs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final d = _drugs[i] as Map<String, dynamic>;
                        final stock = (d['total_stock'] as num?)?.toInt() ?? 0;
                        final tiers = (d['price_tiers'] as List<dynamic>? ?? []);
                        return Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            title: Text(d['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${d['barcode']} • Stok: $stock ${d['unit']}', style: const TextStyle(fontSize: 12)),
                                if (tiers.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Wrap(
                                      spacing: 4,
                                      children: tiers.map((t) => Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.shade50,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: Colors.amber.shade300),
                                        ),
                                        child: Text(
                                          '${t['label']} ≥${t['min_qty']}: ${formatRp(t['price'])}',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                        ),
                                      )).toList(),
                                    ),
                                  ),
                              ],
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(formatRp(d['sell_price']), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF006CB5))),
                                const Text('+ Tambah', style: TextStyle(fontSize: 11, color: Color(0xFF006CB5))),
                              ],
                            ),
                            onTap: () => _addToCart(d),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildCartPanel() {
    final paidVal = double.tryParse(_paidCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final change = paidVal - _grandTotal;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Pilihan Jenis Pasien
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Jenis Transaksi / Pasien', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'Pasien Umum', label: Text('Umum', style: TextStyle(fontSize: 12))),
                    ButtonSegment(value: 'Pasien Klinik', label: Text('Klinik', style: TextStyle(fontSize: 12))),
                    ButtonSegment(value: 'Pasien PRB', label: Text('PRB', style: TextStyle(fontSize: 12))),
                  ],
                  selected: {_patientType},
                  onSelectionChanged: (s) => _onPatientTypeChanged(s.first),
                ),
                if (_patientType == 'Pasien Klinik') ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Resep Klinik (Tunai)'),
                        selected: _clinicRxType == 'umum',
                        onSelected: (_) => setState(() => _clinicRxType = 'umum'),
                      ),
                      ChoiceChip(
                        label: const Text('Klinik JKN (Tagihan)'),
                        selected: _clinicRxType == 'jkn',
                        onSelected: (_) => setState(() => _clinicRxType = 'jkn'),
                      ),
                    ],
                  ),
                ],
                if (_patientType != 'Pasien Umum') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: _selectedPatientId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Pilih Nama Pasien',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: _patients.map<DropdownMenuItem<int>>((p) {
                      return DropdownMenuItem<int>(
                        value: p['id'] as int,
                        child: Text(p['name'] ?? '-', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _selectedPatientId = v),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Daftar Item Keranjang
        if (_cart.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text('Belum ada obat di keranjang.', style: TextStyle(color: Colors.grey.shade600)),
              ),
            ),
          )
        else
          ...List.generate(_cart.length, (i) {
            final item = _cart[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.drug['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text('${formatRp(item.activePrice)} / ${item.drug['unit']}', style: const TextStyle(fontSize: 12, color: Color(0xFF006CB5))),
                              if (item.activeTierLabel != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(4)),
                                  child: Text(item.activeTierLabel!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline, size: 22),
                          onPressed: () => _changeQty(i, -1),
                        ),
                        Text('${item.qty}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline, size: 22),
                          onPressed: () => _changeQty(i, 1),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 82,
                      child: Text(
                        formatRp(item.subtotal),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

        const SizedBox(height: 12),

        // Kartu Foto Resep (Kamera / Galeri)
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _patientType == 'Pasien Umum'
                          ? 'Lampiran Foto Resep (Opsional)'
                          : 'Foto Resep Fisik ($_patientType)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    if (_prescriptionFile != null)
                      TextButton.icon(
                        onPressed: () => setState(() => _prescriptionFile = null),
                        icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                        label: const Text('Hapus', style: TextStyle(fontSize: 12, color: Colors.red)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickPrescription(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: const Text('Foto Kamera', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickPrescription(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Pilih Galeri', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                if (_prescriptionFile != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      _prescriptionFile!,
                      cacheWidth: 600,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Ringkasan & Pembayaran
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('TOTAL TAGIHAN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    Text(formatRp(_grandTotal), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: Color(0xFF006CB5))),
                  ],
                ),
                if (_isCashSale) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _paidCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Uang Bayar Tunai (Rp)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        label: const Text('Uang Pas'),
                        onPressed: () => setState(() => _paidCtrl.text = '${_grandTotal.round()}'),
                      ),
                      for (final nom in [10000, 20000, 50000, 100000])
                        ActionChip(
                          label: Text(formatRp(nom)),
                          onPressed: () => setState(() => _paidCtrl.text = '$nom'),
                        ),
                    ],
                  ),
                  if (paidVal > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Kembalian:', style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(
                          formatRp(change),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: change >= 0 ? const Color(0xFF006CB5) : const Color(0xFFE31E24),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Transaksi (Opsional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _submitting ? null : _submitCheckout,
                    icon: const Icon(Icons.check_circle_outline),
                    label: _submitting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(
                            _isCashSale ? 'PROSES PEMBAYARAN' : 'SIMPAN TAGIHAN',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 900;

    if (isTablet) {
      return Row(
        children: [
          Expanded(flex: 6, child: _buildCatalogPanel()),
          const VerticalDivider(width: 1),
          Expanded(flex: 5, child: _buildCartPanel()),
        ],
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              tabs: [
                const Tab(icon: Icon(Icons.medication_outlined), text: 'Katalog & Scan'),
                Tab(icon: const Icon(Icons.shopping_cart_outlined), text: 'Keranjang ($_totalItems)'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCatalogPanel(),
                _buildCartPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
