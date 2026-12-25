import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/excel_import_service.dart';
import '../widgets/common_widgets.dart';

class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({
    super.key,
    required this.equipmentList,
    required this.employees,
    required this.onMasterDataUpdated,
  });

  final List<EquipmentItem> equipmentList;
  final List<Employee> employees;
  final Future<void> Function() onMasterDataUpdated;

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _empQuery = '';
  String _eqQuery = '';
  int _totalReports = 0;
  List<Map<String, dynamic>> _workCategories = [];
  String _categoryQuery = ''; 

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadStats();
    _loadWorkCategories();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    final cnt = await DatabaseService.instance.getTotalReportsCount();
    if (!mounted) return;
    setState(() => _totalReports = cnt);
  }

  Future<void> _loadWorkCategories() async {
    final rows = await DatabaseService.instance.getWorkCategories();
    if (mounted) setState(() => _workCategories = rows);
  }

  Future<void> _showWorkCategoryDialog({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: existing?['name']?.toString() ?? '');
    final description = TextEditingController(text: existing?['description']?.toString() ?? '');
    final active = ValueNotifier<bool>((existing?['is_active'] as int? ?? 1) == 1);
    final saved = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Add Work Category' : 'Edit Work Category'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Category name *')),
        const SizedBox(height: 8),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'Description / Arabic name')),
        ValueListenableBuilder<bool>(valueListenable: active, builder: (_, value, __) => SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'), value: value, onChanged: (v) => active.value = v)),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
    ));
    if (saved == true && name.text.trim().isNotEmpty) {
      try {
        await DatabaseService.instance.saveWorkCategory(id: existing?['id'] as int?, name: name.text, description: description.text, active: active.value);
        await _loadWorkCategories();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save category: $e')));
      }
    }
    name.dispose(); description.dispose(); active.dispose();
  }

  Future<void> _importEmployeesExcel() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (files.isEmpty) return;
    final pf = files.first;
    final bytes = await pf.readAsBytes();
    final rows = ExcelImportService.parseTableBytes(bytes, pf.name);
    final parsed = ExcelImportService.extractEmployees(rows);
    if (parsed.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not find employees. Expected columns like: Code No, Name, Job Title, SAP No, Area.',
          ),
        ),
      );
      return;
    }
    final added = await DatabaseService.instance.upsertEmployeeBatch(parsed);
    await widget.onMasterDataUpdated();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primary,
        content: Text('Imported $added employees from ${pf.name}.'),
      ),
    );
  }

  Future<void> _importEquipmentExcel() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (files.isEmpty) return;
    final pf = files.first;
    final bytes = await pf.readAsBytes();
    final rows = ExcelImportService.parseTableBytes(bytes, pf.name);
    final parsed = ExcelImportService.extractEquipment(rows);
    if (parsed.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not find equipment tags. Expected columns like: Motor Tag, Description, KW, V, RPM.',
          ),
        ),
      );
      return;
    }
    final added = await DatabaseService.instance.upsertEquipmentBatch(parsed);
    await widget.onMasterDataUpdated();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primary,
        content: Text('Imported $added equipment tags from ${pf.name}.'),
      ),
    );
  }

  Future<void> _exportBackup() async {
    final jsonStr = await DatabaseService.instance.exportBackupJson();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toString().substring(0, 10);
    final file = File(p.join(dir.path, 'CementMaintBackup_$stamp.json'));
    await file.writeAsString(jsonStr, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Cement Maint Log Backup ($stamp)',
      ),
    );
  }

  Future<void> _restoreBackup() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    try {
      final res = await DatabaseService.instance.restoreBackupJson(
        String.fromCharCodes(bytes),
      );
      await widget.onMasterDataUpdated();
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primary,
          content: Text(
            'Restored ${res['reports']} reports, ${res['employees']} staff, ${res['equipment']} tags.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade700, content: Text('Invalid backup file: $e')),
      );
    }
  }

  Future<void> _showEmployeeDialog({Employee? existing}) async {
    final codeCtrl = TextEditingController(text: existing?.codeNo ?? '');
    final sapCtrl = TextEditingController(text: existing?.sapNo ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final titleCtrl = TextEditingController(text: existing?.jobTitle ?? '');
    final areaCtrl = TextEditingController(text: existing?.area ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Employee' : 'Edit Employee'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                enabled: existing == null,
                decoration: const InputDecoration(labelText: 'Code No. *'),
              ),
              TextField(
                controller: sapCtrl,
                decoration: const InputDecoration(labelText: 'SAP No.'),
              ),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name *'),
              ),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Job Title (e.g. Technician)'),
              ),
              TextField(
                controller: areaCtrl,
                decoration: const InputDecoration(labelText: 'Area / Shift'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && codeCtrl.text.trim().isNotEmpty && nameCtrl.text.trim().isNotEmpty) {
      await DatabaseService.instance.upsertEmployee(
        Employee(
          codeNo: codeCtrl.text.trim(),
          sapNo: sapCtrl.text.trim(),
          name: nameCtrl.text.trim(),
          jobTitle: titleCtrl.text.trim(),
          area: areaCtrl.text.trim(),
        ),
      );
      await widget.onMasterDataUpdated();
    }
    codeCtrl.dispose();
    sapCtrl.dispose();
    nameCtrl.dispose();
    titleCtrl.dispose();
    areaCtrl.dispose();
  }

  Future<void> _showEquipmentDialog({EquipmentItem? existing}) async {
    final tagCtrl = TextEditingController(text: existing?.tag ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final kwCtrl = TextEditingController(text: existing?.kw ?? '');
    final voltCtrl = TextEditingController(text: existing?.voltage ?? '');
    final rpmCtrl = TextEditingController(text: existing?.rpm ?? '');
    final deCtrl = TextEditingController(text: existing?.bearingDe ?? '');
    final ndeCtrl = TextEditingController(text: existing?.bearingNde ?? '');
    final makeCtrl = TextEditingController(text: existing?.make ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Equipment Tag' : 'Edit Equipment'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: tagCtrl,
                enabled: existing == null,
                decoration: const InputDecoration(labelText: 'Tag No. *'),
              ),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Equipment Name / Description *'),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: kwCtrl,
                      decoration: const InputDecoration(labelText: 'Power (kW)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: voltCtrl,
                      decoration: const InputDecoration(labelText: 'Voltage (V)'),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: rpmCtrl,
                      decoration: const InputDecoration(labelText: 'RPM'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: makeCtrl,
                      decoration: const InputDecoration(labelText: 'Make'),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: deCtrl,
                      decoration: const InputDecoration(labelText: 'DE Bearing'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: ndeCtrl,
                      decoration: const InputDecoration(labelText: 'NDE Bearing'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && tagCtrl.text.trim().isNotEmpty) {
      await DatabaseService.instance.upsertEquipment(
        EquipmentItem(
          tag: tagCtrl.text.trim(),
          description: descCtrl.text.trim(),
          kw: kwCtrl.text.trim(),
          voltage: voltCtrl.text.trim(),
          rpm: rpmCtrl.text.trim(),
          bearingDe: deCtrl.text.trim(),
          bearingNde: ndeCtrl.text.trim(),
          make: makeCtrl.text.trim(),
        ),
      );
      await widget.onMasterDataUpdated();
    }
    tagCtrl.dispose();
    descCtrl.dispose();
    kwCtrl.dispose();
    voltCtrl.dispose();
    rpmCtrl.dispose();
    deCtrl.dispose();
    ndeCtrl.dispose();
    makeCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final qEmp = _empQuery.trim().toLowerCase();
    final filteredEmployees = widget.employees.where((e) {
      if (qEmp.isEmpty) return true;
      return e.codeNo.toLowerCase().contains(qEmp) ||
          e.sapNo.toLowerCase().contains(qEmp) ||
          e.name.toLowerCase().contains(qEmp) ||
          e.jobTitle.toLowerCase().contains(qEmp) ||
          e.area.toLowerCase().contains(qEmp);
    }).toList();

    final qEq = _eqQuery.trim().toLowerCase();
    final filteredEquipment = widget.equipmentList.where((e) {
      if (qEq.isEmpty) return true;
      return e.tag.toLowerCase().contains(qEq) ||
          e.description.toLowerCase().contains(qEq) ||
          e.make.toLowerCase().contains(qEq);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Master Data & Backup',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${widget.employees.length} Staff • ${widget.equipmentList.length} Tags • $_totalReports Reports',
              style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'backup') _exportBackup();
              if (v == 'restore') _restoreBackup();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'backup',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.backup_outlined),
                  title: Text('Export JSON Backup'),
                ),
              ),
              PopupMenuItem(
                value: 'restore',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.restore_outlined),
                  title: Text('Restore JSON Backup'),
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFFCBD5E1),
          tabs: [
            Tab(text: 'Employees (${widget.employees.length})'),
            Tab(text: 'Equipment (${widget.equipmentList.length})'),
            Tab(text: 'Work Categories (${_workCategories.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Employees Tab
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.upload_file, size: 18),
                            label: const Text('Import Excel/CSV'),
                            onPressed: _importEmployeesExcel,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text('Add'),
                          onPressed: () => _showEmployeeDialog(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Search employee code, SAP, name...',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: AppColors.surface,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                      onChanged: (v) => setState(() => _empQuery = v),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  itemCount: filteredEmployees.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final emp = filteredEmployees[idx];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          child: Text(
                            emp.codeNo,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        title: Text(
                          emp.name,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        subtitle: Text(
                          [
                            if (emp.jobTitle.isNotEmpty) emp.jobTitle,
                            if (emp.sapNo.isNotEmpty) 'SAP: ${emp.sapNo}',
                            if (emp.area.isNotEmpty) emp.area,
                          ].join(' • '),
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'edit') await _showEmployeeDialog(existing: emp);
                            if (v == 'del') {
                              await DatabaseService.instance.deleteEmployee(emp.codeNo);
                              await widget.onMasterDataUpdated();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'del', child: Text('Delete')),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Equipment Tab
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.upload_file, size: 18),
                            label: const Text('Import Excel/CSV'),
                            onPressed: _importEquipmentExcel,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Tag'),
                          onPressed: () => _showEquipmentDialog(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Search equipment tag, description, make...',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: AppColors.surface,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                      onChanged: (v) => setState(() => _eqQuery = v),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  itemCount: filteredEquipment.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final eq = filteredEquipment[idx];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: ListTile(
                        dense: true,
                        title: Text(
                          eq.tag,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: AppColors.primary,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              eq.description,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textDark),
                            ),
                            if (eq.quickSpecSummary.isNotEmpty)
                              Text(
                                eq.quickSpecSummary,
                                style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'edit') await _showEquipmentDialog(existing: eq);
                            if (v == 'del') {
                              await DatabaseService.instance.deleteEquipment(eq.tag);
                              await widget.onMasterDataUpdated();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'del', child: Text('Delete')),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Work categories master-data tab
          Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 8), child: Column(children: [
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => _showWorkCategoryDialog(), icon: const Icon(Icons.add), label: const Text('Add Work Category'))),
              const SizedBox(height: 8),
              TextField(decoration: const InputDecoration(hintText: 'Search categories...', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()), onChanged: (v) => setState(() => _categoryQuery = v)),
              const SizedBox(height: 6),
              const Text('Categories marked inactive remain in historical records and are not deleted.', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ])),
            Expanded(child: ListView.separated(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), itemCount: _workCategories.where((c) => '${c['name']} ${c['description']}'.toLowerCase().contains(_categoryQuery.toLowerCase())).length, separatorBuilder: (_, __) => const SizedBox(height: 6), itemBuilder: (context, index) {
              final rows = _workCategories.where((c) => '${c['name']} ${c['description']}'.toLowerCase().contains(_categoryQuery.toLowerCase())).toList();
              final category = rows[index];
              final isActive = (category['is_active'] as int? ?? 1) == 1;
              return Card(child: ListTile(leading: Icon(Icons.category_outlined, color: isActive ? AppColors.primary : AppColors.textMuted), title: Text(category['name']?.toString() ?? ''), subtitle: Text(category['description']?.toString() ?? ''), trailing: PopupMenuButton<String>(onSelected: (v) async { if (v == 'edit') await _showWorkCategoryDialog(existing: category); if (v == 'disable') { await DatabaseService.instance.deleteWorkCategory(category['id'] as int); await _loadWorkCategories(); } }, itemBuilder: (_) => [const PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'disable', child: Text(isActive ? 'Deactivate' : 'Deactivate (already inactive)'))])));
            })),
          ]),
        ],
      ),
    );
  }
}
