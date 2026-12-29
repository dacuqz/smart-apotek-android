import 'package:flutter/material.dart';
import '../main.dart';

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }
  String _typeFilter = '';
  bool _loading = true;
  List<dynamic> _patients = [];

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  Future<void> _loadPatients() async {
    setState(() => _loading = true);
    try {
      final q = Uri.encodeQueryComponent(_searchCtrl.text.trim());
      final t = Uri.encodeQueryComponent(_typeFilter);
      final res = await ApiClient.get('/patients?search=$q&patient_type=$t');
      if (res['success'] == true) {
        setState(() => _patients = res['data'] as List<dynamic>);
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _showFormDialog({Map<String, dynamic>? existing}) async {
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone_wa'] ?? '');
    final addrCtrl = TextEditingController(text: existing?['address'] ?? '');
    String type = existing?['patient_type'] ?? 'Pasien Umum';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? 'Tambah Pasien Baru' : 'Edit Data Pasien', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap *', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Jenis Pasien *', border: OutlineInputBorder(), isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'Pasien Umum', child: Text('Pasien Umum')),
                    DropdownMenuItem(value: 'Pasien Klinik', child: Text('Pasien Klinik')),
                    DropdownMenuItem(value: 'Pasien PRB', child: Text('Pasien PRB (BPJS)')),
                  ],
                  onChanged: (v) => setD(() => type = v ?? 'Pasien Umum'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'No. HP / WhatsApp', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addrCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Alamat', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final path = existing == null ? '/patients' : '/patients/${existing['id']}/update';
                final res = await ApiClient.post(path, {
                  'name': nameCtrl.text.trim(),
                  'patient_type': type,
                  'phone_wa': phoneCtrl.text.trim(),
                  'address': addrCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res['message'] ?? 'Tersimpan')),
                  );
                }
                _loadPatients();
              },
              child: const Text('Simpan'),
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
        onPressed: () => _showFormDialog(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Pasien Baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _loadPatients(),
                  decoration: InputDecoration(
                    hintText: 'Cari nama / WA / alamat pasien...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final opt in [
                        ['', 'Semua'],
                        ['Pasien Umum', 'Umum'],
                        ['Pasien Klinik', 'Klinik'],
                        ['Pasien PRB', 'PRB'],
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(opt[1], style: const TextStyle(fontSize: 12)),
                            selected: _typeFilter == opt[0],
                            onSelected: (_) {
                              setState(() => _typeFilter = opt[0]);
                              _loadPatients();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadPatients,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _patients.isEmpty
                      ? const Center(child: Text('Belum ada data pasien.'))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                          itemCount: _patients.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final p = _patients[i] as Map<String, dynamic>;
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFFCCFBF1),
                                  child: Text(
                                    (p['name']?.toString().isNotEmpty == true) ? p['name'][0].toUpperCase() : 'P',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                                  ),
                                ),
                                title: Text(p['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                subtitle: Text(
                                  '${p['patient_type']} ${p['phone_wa'] != '' ? '• ${p['phone_wa']}' : ''}\n${p['address'] != '' ? p['address'] : '-'}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                isThreeLine: true,
                                trailing: IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => _showFormDialog(existing: p),
                                ),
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
