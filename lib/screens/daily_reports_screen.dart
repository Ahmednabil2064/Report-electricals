import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/pdf_service.dart';
import '../widgets/common_widgets.dart';

class DailyReportsScreen extends StatefulWidget {
  const DailyReportsScreen({
    super.key,
    required this.equipmentList,
    required this.employees,
    required this.onDataChanged,
  });

  final List<EquipmentItem> equipmentList;
  final List<Employee> employees;
  final VoidCallback onDataChanged;

  @override
  State<DailyReportsScreen> createState() => _DailyReportsScreenState();
}

class _StaffEntryRow {
  _StaffEntryRow({String initialCode = '', Employee? initialEmp, this.performanceScore = 100})
      : codeController = TextEditingController(text: initialCode),
        matchedEmployee = initialEmp;

  final TextEditingController codeController;
  Employee? matchedEmployee;
  bool notFound = false;
  double performanceScore = 100;

  void dispose() {
    codeController.dispose();
  }
}

class _DailyReportsScreenState extends State<DailyReportsScreen> {
  final _tagController = TextEditingController();
  final _equipNameController = TextEditingController();
  final _detailsController = TextEditingController();
  final _scrollController = ScrollController();

  DateTime _selectedDate = DateTime.now();
  WorkType _selectedWorkType = WorkType.preventiveMaintenance;
  EquipmentItem? _selectedEquipment;
  List<MaintenanceReport> _dailyReports = [];
  bool _loading = false;
  bool _saving = false;
  bool _formExpanded = true;
  int? _editingReportId;
  int _editingSeq = 1;

  final List<_StaffEntryRow> _staffRows = [];

  String get _dateKey => DateFormat('yyyy-MM-dd').format(_selectedDate);

  @override
  void initState() {
    super.initState();
    _addStaffRow();
    _loadReports();
  }

  @override
  void dispose() {
    _tagController.dispose();
    _equipNameController.dispose();
    _detailsController.dispose();
    _scrollController.dispose();
    for (final row in _staffRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _loadReports() async {
    setState(() => _loading = true);
    final reports = await DatabaseService.instance.getReportsByDate(_dateKey);
    if (!mounted) return;
    setState(() {
      _dailyReports = reports;
      _loading = false;
    });
  }

  Employee? _findEmployeeSync(String code) {
    final q = code.trim().toLowerCase();
    if (q.isEmpty) return null;
    for (final e in widget.employees) {
      if (e.codeNo.toLowerCase() == q ||
          e.name.toLowerCase() == q ||
          (e.sapNo.isNotEmpty && e.sapNo.toLowerCase() == q)) {
        return e;
      }
    }
    return null;
  }

  EquipmentItem? _findEquipmentSync(String tag) {
    final q = tag.trim().toLowerCase();
    if (q.isEmpty) return null;
    for (final e in widget.equipmentList) {
      if (e.tag.toLowerCase() == q) return e;
    }
    return null;
  }

  void _addStaffRow({Employee? emp}) {
    if (_staffRows.length >= DatabaseService.maxTechsPerReport) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 6 maintenance staff signatures per report.'),
        ),
      );
      return;
    }
    setState(() {
      _staffRows.add(
        _StaffEntryRow(
          initialCode: emp?.codeNo ?? '',
          initialEmp: emp,
        ),
      );
    });
  }

  void _removeStaffRow(int index) {
    setState(() {
      final removed = _staffRows.removeAt(index);
      removed.dispose();
      if (_staffRows.isEmpty) {
        _staffRows.add(_StaffEntryRow());
      }
    });
  }

  void _clearForm({bool collapseIfFull = false}) {
    for (final r in _staffRows) {
      r.dispose();
    }
    _staffRows.clear();
    _staffRows.add(_StaffEntryRow());
    setState(() {
      _editingReportId = null;
      _editingSeq = 1;
      _selectedEquipment = null;
      _tagController.clear();
      _equipNameController.clear();
      _detailsController.clear();
      _selectedWorkType = WorkType.preventiveMaintenance;
      if (collapseIfFull && _dailyReports.length >= DatabaseService.maxReportsPerDay) {
        _formExpanded = false;
      }
    });
  }

  void _startEditReport(MaintenanceReport report) {
    for (final r in _staffRows) {
      r.dispose();
    }
    _staffRows.clear();
    for (final t in report.technicians) {
      final emp = _findEmployeeSync(t.codeNo) ??
          Employee(
            codeNo: t.codeNo,
            sapNo: t.sapNo,
            name: t.name,
            jobTitle: t.jobTitle,
          );
      _staffRows.add(_StaffEntryRow(initialCode: t.codeNo, initialEmp: emp, performanceScore: t.performanceScore.toDouble()));
    }
    if (_staffRows.isEmpty) {
      _staffRows.add(_StaffEntryRow());
    }

    setState(() {
      _editingReportId = report.id;
      _editingSeq = report.dailySeq;
      _tagController.text = report.equipmentTag;
      _equipNameController.text = report.equipmentName;
      _selectedEquipment = _findEquipmentSync(report.equipmentTag);
      _selectedWorkType = report.workType;
      _detailsController.text = report.workDetails;
      _formExpanded = true;
    });

    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Select Report Date',
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      await _loadReports();
    }
  }

  Future<void> _shiftDate(int days) async {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
    await _loadReports();
  }

  Future<void> _pickEquipment() async {
    final picked = await showEquipmentPickerSheet(
      context,
      equipmentList: widget.equipmentList,
    );
    if (picked != null) {
      setState(() {
        _selectedEquipment = picked;
        _tagController.text = picked.tag;
        _equipNameController.text = picked.description;
      });
    }
  }

  Future<void> _saveReport() async {
    final tag = _tagController.text.trim();
    final equipName = _equipNameController.text.trim();
    final details = _detailsController.text.trim();

    if (tag.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select or enter an Equipment Tag Number.')),
      );
      return;
    }
    if (details.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter maintenance work details (English or Arabic).')),
      );
      return;
    }

    // Collect signed staff (unique, valid matched employees)
    final seenCodes = <String>{};
    final techs = <ReportTechnician>[];
    for (final row in _staffRows) {
      final code = row.codeController.text.trim();
      if (code.isEmpty) continue;
      final emp = row.matchedEmployee ?? _findEmployeeSync(code);
      if (emp == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Employee code "$code" not found. Check code or add in Data tab.'),
          ),
        );
        return;
      }
      final key = emp.codeNo.toLowerCase();
      if (seenCodes.contains(key)) {
        continue; // avoid duplicate signature
      }
      seenCodes.add(key);
      techs.add(ReportTechnician(codeNo: emp.codeNo, sapNo: emp.sapNo, name: emp.name, jobTitle: emp.jobTitle, performanceScore: row.performanceScore.round()));
    }

    if (techs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least 1 maintenance employee code to sign.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final report = MaintenanceReport(
        id: _editingReportId,
        reportDate: _dateKey,
        dailySeq: _editingSeq,
        equipmentTag: tag,
        equipmentName: equipName.isEmpty ? tag : equipName,
        workType: _selectedWorkType,
        workDetails: details,
        technicians: techs,
        createdAt: '',
        updatedAt: '',
      );

      final isEdit = _editingReportId != null;
      await DatabaseService.instance.saveReport(report);
      await _loadReports();
      widget.onDataChanged();

      if (!mounted) return;
      _clearForm(collapseIfFull: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primary,
          content: Text(
            isEdit
                ? 'Report updated successfully.'
                : 'Report archived (${_dailyReports.length}/${DatabaseService.maxReportsPerDay} for $_dateKey).',
          ),
        ),
      );
    } on DailyLimitExceededException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade700, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteReport(MaintenanceReport report) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Report?'),
        content: Text(
          'Delete Report #${report.dailySeq} (${report.equipmentTag}) from ${report.reportDate}?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && report.id != null) {
      await DatabaseService.instance.deleteReport(report.id!);
      if (_editingReportId == report.id) {
        _clearForm();
      }
      await _loadReports();
      widget.onDataChanged();
    }
  }

  Future<void> _exportDailyPdf() async {
    final pdfFile = await PdfService.instance.generateDailyReportPdf(
      date: _dateKey,
      reports: _dailyReports,
    );
    if (!mounted) return;
    await showPdfActionsSheet(
      context,
      pdfFile: pdfFile,
      title: 'Daily Maintenance Report ($_dateKey)',
      shareMessage:
          'Daily Maintenance Report — $_dateKey (${_dailyReports.length} entries).',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFull = false;
    final progress = 0.0;
    final detailsDir = detectTextDirection(_detailsController.text);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Image.asset('assets/images/report_logo.png', fit: BoxFit.contain),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily Maintenance Log',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  'National Cement Company (NCC)',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFFCBD5E1)),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Export PDF / Share',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _exportDailyPdf,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadReports,
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: [
            // Date Header & Daily Counter (X / 10)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _shiftDate(-1),
                        icon: const Icon(Icons.chevron_left, color: AppColors.primary),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: _pickDate,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.calendar_today, size: 16, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Text(
                                  DateFormat('EEE, dd MMM yyyy').format(_selectedDate),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.edit_calendar, size: 15, color: AppColors.accent),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _shiftDate(1),
                        icon: const Icon(Icons.chevron_right, color: AppColors.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Daily Reports: ${_dailyReports.length} / ${DatabaseService.maxReportsPerDay}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _dailyReports.length >= DatabaseService.maxReportsPerDay
                              ? AppColors.accent
                              : AppColors.textDark,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          setState(() => _selectedDate = DateTime.now());
                          _loadReports();
                        },
                        child: const Text('Today', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: AppColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _dailyReports.length >= DatabaseService.maxReportsPerDay
                            ? AppColors.accent
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // New / Edit Report Entry Card
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _editingReportId != null ? AppColors.accent : AppColors.border,
                  width: _editingReportId != null ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                    onTap: () => setState(() => _formExpanded = !_formExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(
                            _editingReportId != null ? Icons.edit_note : Icons.add_circle_outline,
                            color: _editingReportId != null ? AppColors.accent : AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _editingReportId != null
                                  ? 'Editing Report #$_editingSeq ($_dateKey)'
                                  : 'Add Daily Report (#${_dailyReports.length + 1} of 10)',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _editingReportId != null
                                    ? AppColors.accent
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                          if (_editingReportId != null)
                            TextButton(
                              onPressed: () => _clearForm(),
                              child: const Text('Cancel Edit', style: TextStyle(fontSize: 12)),
                            ),
                          Icon(
                            _formExpanded ? Icons.expand_less : Icons.expand_more,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_formExpanded) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isFull)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.info_outline, color: AppColors.accent, size: 18),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Maximum 10 reports reached for this date. Change date or edit an existing report.',
                                      style: TextStyle(fontSize: 12, color: AppColors.textDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // Equipment Tag No. + Side Equipment Name field
                          const Text(
                            'Equipment Tag Number & Name',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: TextField(
                                  controller: _tagController,
                                  decoration: InputDecoration(
                                    labelText: 'Tag No.',
                                    hintText: 'Select tag...',
                                    suffixIcon: IconButton(
                                      tooltip: 'Browse 588 tags',
                                      icon: const Icon(Icons.search, color: AppColors.primary),
                                      onPressed: _pickEquipment,
                                    ),
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onChanged: (val) {
                                    final eq = _findEquipmentSync(val);
                                    setState(() {
                                      _selectedEquipment = eq;
                                      if (eq != null) {
                                        _equipNameController.text = eq.description;
                                      }
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 6,
                                child: TextField(
                                  controller: _equipNameController,
                                  readOnly: _selectedEquipment != null,
                                  decoration: InputDecoration(
                                    labelText: 'Equipment Name',
                                    hintText: 'Auto-filled from tag',
                                    filled: true,
                                    fillColor: AppColors.bg,
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_selectedEquipment != null &&
                              _selectedEquipment!.quickSpecSummary.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                const Icon(Icons.info_outline, size: 13, color: AppColors.primary),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _selectedEquipment!.quickSpecSummary,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 14),

                          // Work Type Dropdown (all 9 required categories)
                          const Text(
                            'Work Type Category',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<WorkType>(
                            initialValue: _selectedWorkType,
                            isExpanded: true,
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            items: WorkType.values.map((wt) {
                              return DropdownMenuItem<WorkType>(
                                value: wt,
                                child: Row(
                                  children: [
                                    Icon(wt.icon, size: 18, color: wt.color),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${wt.labelEn}  •  ${wt.labelAr}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (wt) {
                              if (wt != null) setState(() => _selectedWorkType = wt);
                            },
                          ),

                          const SizedBox(height: 14),

                          // Bilingual Work Details Input
                          Row(
                            children: [
                              const Text(
                                'Work Details (English / Arabic)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                detailsDir == TextDirection.rtl ? 'RTL' : 'LTR',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _detailsController,
                            textDirection: detailsDir,
                            minLines: 3,
                            maxLines: 6,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Write maintenance work details (English or العربية)...',
                              alignLabelWithHint: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // Maintenance Staff Signatures (up to 6)
                          Row(
                            children: [
                              Text(
                                'Signatures — Staff (${_staffRows.length} / ${DatabaseService.maxTechsPerReport})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.person_add_alt_1, size: 16),
                                label: const Text('Add Person', style: TextStyle(fontSize: 12)),
                                onPressed: _staffRows.length >= DatabaseService.maxTechsPerReport
                                    ? null
                                    : () => _addStaffRow(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...List.generate(_staffRows.length, (i) {
                            final row = _staffRows[i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 108,
                                    child: TextField(
                                      controller: row.codeController,
                                      keyboardType: TextInputType.text,
                                      decoration: InputDecoration(
                                        labelText: 'Code #${i + 1}',
                                        hintText: 'Code / SAP / Name',
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 10,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                      onChanged: (val) {
                                        final emp = _findEmployeeSync(val);
                                        setState(() {
                                          row.matchedEmployee = emp;
                                          row.notFound = val.trim().isNotEmpty && emp == null;
                                        });
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Container(
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: row.matchedEmployee != null
                                            ? const Color(0xFFECFDF5)
                                            : row.notFound
                                                ? const Color(0xFFFEF2F2)
                                                : AppColors.bg,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: row.matchedEmployee != null
                                              ? const Color(0xFF10B981)
                                              : row.notFound
                                                  ? Colors.red.shade300
                                                  : AppColors.border,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  row.matchedEmployee?.name ??
                                                      (row.notFound
                                                          ? 'Code not found'
                                                          : 'Enter code or pick'),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: row.matchedEmployee != null
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                    color: row.matchedEmployee != null
                                                        ? const Color(0xFF065F46)
                                                        : row.notFound
                                                            ? Colors.red.shade700
                                                            : AppColors.textMuted,
                                                  ),
                                                ),
                                                if (row.matchedEmployee != null &&
                                                    row.matchedEmployee!.jobTitle.isNotEmpty)
                                                  Text(
                                                    row.matchedEmployee!.jobTitle,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      color: AppColors.textMuted,
                                                    ),
                                                  ),
                                                const SizedBox(height: 2),
                                                Row(
                                                  children: [
                                                    const Text('Performance', style: TextStyle(fontSize: 9, color: AppColors.textMuted)),
                                                    const Spacer(),
                                                    Text('${row.performanceScore.round()}%', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary)),
                                                  ],
                                                ),
                                                SizedBox(
                                                  height: 22,
                                                  child: Slider(
                                                    min: 0,
                                                    max: 100,
                                                    divisions: 20,
                                                    value: row.performanceScore.clamp(0, 100),
                                                    onChanged: (value) => setState(() => row.performanceScore = value),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () async {
                                              final picked = await showEmployeePickerSheet(
                                                context,
                                                employees: widget.employees,
                                              );
                                              if (picked != null) {
                                                setState(() {
                                                  row.codeController.text = picked.codeNo;
                                                  row.matchedEmployee = picked;
                                                  row.notFound = false;
                                                });
                                              }
                                            },
                                            child: const Padding(
                                              padding: EdgeInsets.all(2),
                                              child: Icon(
                                                Icons.badge_outlined,
                                                size: 18,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_staffRows.length > 1)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.remove_circle_outline,
                                        color: Colors.redAccent,
                                        size: 20,
                                      ),
                                      onPressed: () => _removeStaffRow(i),
                                    ),
                                ],
                              ),
                            );
                          }),

                          const SizedBox(height: 10),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  _editingReportId != null ? AppColors.accent : AppColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape:
                                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(_editingReportId != null ? Icons.check : Icons.save_outlined),
                            label: Text(
                              _editingReportId != null
                                  ? 'Update Maintenance Report'
                                  : 'Save & Archive Report',
                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                            ),
                            onPressed: (isFull || _saving) ? null : _saveReport,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Saved Reports Header + Export Button
            Row(
              children: [
                Text(
                  'Archived on $_dateKey (${_dailyReports.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const Spacer(),
                if (_dailyReports.isNotEmpty)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.whatsapp.withValues(alpha: 0.14),
                      foregroundColor: AppColors.whatsapp,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text(
                      'Export PDF',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    onPressed: _exportDailyPdf,
                  ),
              ],
            ),
            const SizedBox(height: 8),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_dailyReports.isEmpty)
              EmptyStateCard(
                icon: Icons.assignment_outlined,
                title: 'No Reports Yet for $_dateKey',
                subtitle: 'Fill out the form above to archive up to 10 maintenance reports today.',
              )
            else
              ..._dailyReports.map((r) => _buildReportListCard(r)),
          ],
        ),
      ),
    );
  }

  Widget _buildReportListCard(MaintenanceReport r) {
    final detailsDir = detectTextDirection(r.workDetails);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '#${r.dailySeq}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.equipmentTag,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      Text(
                        r.equipmentName,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                WorkTypeBadge(workType: r.workType, compact: true),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                r.workDetails,
                textDirection: detailsDir,
                style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.45),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: r.technicians.map((t) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '[${t.codeNo}] ${t.name}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit', style: TextStyle(fontSize: 12)),
                  onPressed: () => _startEditReport(r),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Delete', style: TextStyle(fontSize: 12)),
                  onPressed: () => _deleteReport(r),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
