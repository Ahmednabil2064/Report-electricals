import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/pdf_service.dart';
import '../widgets/common_widgets.dart';

enum _PeriodPreset {
  allTime('All Time'),
  thisMonth('This Month'),
  last30('Last 30 Days'),
  custom('Custom Range');

  const _PeriodPreset(this.label);
  final String label;
}

class EmployeeEvaluationScreen extends StatefulWidget {
  const EmployeeEvaluationScreen({
    super.key,
    required this.employees,
    required this.refreshToken,
  });

  final List<Employee> employees;
  final int refreshToken;

  @override
  State<EmployeeEvaluationScreen> createState() => _EmployeeEvaluationScreenState();
}

class _EmployeeEvaluationScreenState extends State<EmployeeEvaluationScreen> {
  final _codeController = TextEditingController();
  final _notesController = TextEditingController();

  Employee? _selectedEmployee;
  List<MaintenanceReport> _allPeriodReports = [];
  List<MaintenanceReport> _filteredReports = [];
  WorkType? _filterWorkType;
  _PeriodPreset _period = _PeriodPreset.allTime;
  DateTimeRange? _customRange;

  int _ratingScore = 0;
  bool _loading = false;
  bool _savingEval = false;
  String? _evalSavedAt;
  String _attendanceStatus = 'Present';
  String _shiftFrom = '';
  String _shiftTo = '';
  DateTime _attendanceDate = DateTime.now();
  Map<String, int> _attendanceSummary = {};
  List<Map<String, dynamic>> _attendanceRows = [];

  @override
  void didUpdateWidget(covariant EmployeeEvaluationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken && _selectedEmployee != null) {
      _loadEmployeeData(_selectedEmployee!);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? get _averageWorkScore {
    final scores = _allPeriodReports.expand((r) => r.technicians).where((t) => t.codeNo == _selectedEmployee?.codeNo).map((t) => t.performanceScore).toList();
    if (scores.isEmpty) return null;
    return scores.reduce((a, b) => a + b) / scores.length;
  }

  String? get _fromDate {
    final now = DateTime.now();
    switch (_period) {
      case _PeriodPreset.allTime:
        return null;
      case _PeriodPreset.thisMonth:
        return DateFormat('yyyy-MM-dd').format(DateTime(now.year, now.month, 1));
      case _PeriodPreset.last30:
        return DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 30)));
      case _PeriodPreset.custom:
        return _customRange == null
            ? null
            : DateFormat('yyyy-MM-dd').format(_customRange!.start);
    }
  }

  String? get _toDate {
    if (_period == _PeriodPreset.custom && _customRange != null) {
      return DateFormat('yyyy-MM-dd').format(_customRange!.end);
    }
    return null;
  }

  String get _periodLabel {
    if (_period == _PeriodPreset.custom && _customRange != null) {
      final f = DateFormat('yyyy-MM-dd');
      return '${f.format(_customRange!.start)} to ${f.format(_customRange!.end)}';
    }
    return _period.label;
  }

  Employee? _findEmployeeSync(String q) {
    final cleaned = q.trim().toLowerCase();
    if (cleaned.isEmpty) return null;
    for (final e in widget.employees) {
      if (e.codeNo.toLowerCase() == cleaned ||
          (e.sapNo.isNotEmpty && e.sapNo.toLowerCase() == cleaned)) {
        return e;
      }
    }
    return null;
  }

  Future<void> _loadEmployeeData(Employee emp) async {
    setState(() => _loading = true);
    final all = await DatabaseService.instance.getReportsByEmployee(
      emp.codeNo,
      sapNo: emp.sapNo,
      fromDate: _fromDate,
      toDate: _toDate,
    );
    final eval = await DatabaseService.instance.getEvaluation(emp.codeNo);
    final attendanceSummary = await DatabaseService.instance.getAttendanceSummary(emp.codeNo, fromDate: _fromDate, toDate: _toDate);
    final attendanceRows = await DatabaseService.instance.getAttendance(emp.codeNo, fromDate: _fromDate, toDate: _toDate);
    if (!mounted) return;
    setState(() {
      _allPeriodReports = all;
      _filteredReports = _filterWorkType == null
          ? all
          : all.where((r) => r.workType == _filterWorkType).toList();
      _ratingScore = eval?.score ?? 0;
      _notesController.text = eval?.notes ?? '';
      _evalSavedAt = eval?.updatedAt;
      _attendanceSummary = attendanceSummary;
      _attendanceRows = attendanceRows;
      _loading = false;
    });
  }

  void _applyWorkTypeFilter(WorkType? wt) {
    setState(() {
      _filterWorkType = wt;
      _filteredReports = wt == null
          ? _allPeriodReports
          : _allPeriodReports.where((r) => r.workType == wt).toList();
    });
  }

  Future<void> _onCodeChanged(String val) async {
    final emp = _findEmployeeSync(val);
    if (emp != null) {
      setState(() => _selectedEmployee = emp);
      await _loadEmployeeData(emp);
    } else if (val.trim().isEmpty) {
      setState(() {
        _selectedEmployee = null;
        _allPeriodReports = [];
        _filteredReports = [];
        _ratingScore = 0;
        _notesController.clear();
        _evalSavedAt = null;
      });
    } else {
      setState(() {
        _selectedEmployee = null;
        _allPeriodReports = [];
        _filteredReports = [];
      });
    }
  }

  Future<void> _pickEmployee() async {
    final emp = await showEmployeePickerSheet(context, employees: widget.employees);
    if (emp != null) {
      setState(() {
        _codeController.text = emp.codeNo;
        _selectedEmployee = emp;
      });
      await _loadEmployeeData(emp);
    }
  }

  Future<void> _selectPeriod(_PeriodPreset p) async {
    if (p == _PeriodPreset.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
        initialDateRange: _customRange ??
            DateTimeRange(
              start: DateTime.now().subtract(const Duration(days: 30)),
              end: DateTime.now(),
            ),
      );
      if (picked == null) return;
      setState(() {
        _customRange = picked;
        _period = p;
      });
    } else {
      setState(() => _period = p);
    }
    if (_selectedEmployee != null) {
      await _loadEmployeeData(_selectedEmployee!);
    }
  }


  Future<void> _saveAttendanceRecord() async {
    final emp = _selectedEmployee;
    if (emp == null) return;
    final date = DateFormat('yyyy-MM-dd').format(_attendanceDate);
    await DatabaseService.instance.saveAttendance(
      employeeCode: emp.codeNo, date: date, status: _attendanceStatus,
      shiftFrom: _shiftFrom, shiftTo: _shiftTo,
    );
    await _loadEmployeeData(emp);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Attendance saved for ${emp.name} — $date')));
  }

  Widget _attendanceCard() {
    final statuses = ['Present', 'Absent', 'Sick Leave', 'Annual Leave', 'Shift Change'];
    final present = _attendanceSummary['Present'] ?? 0;
    final absent = _attendanceSummary['Absent'] ?? 0;
    final sick = _attendanceSummary['Sick Leave'] ?? 0;
    final shift = _attendanceSummary['Shift Change'] ?? 0;
    final attendanceDays = present + absent;
    final attendancePct = attendanceDays == 0 ? 0 : (present * 100 / attendanceDays).round();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Row(children: [Icon(Icons.event_available_outlined, color: AppColors.primary), SizedBox(width: 8), Text('Attendance & Shift Management', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14))]),
        const SizedBox(height: 10),
        Wrap(spacing: 7, runSpacing: 7, children: [
          _attendanceMetric('Present', '$present', Colors.green), _attendanceMetric('Absent', '$absent', Colors.red),
          _attendanceMetric('Sick leave', '$sick', Colors.orange), _attendanceMetric('Shift changes', '$shift', Colors.blue),
          _attendanceMetric('Attendance rate', '$attendancePct%', AppColors.primary),
        ]),
        const Divider(height: 22),
        OutlinedButton.icon(onPressed: () async { final picked = await showDatePicker(context: context, initialDate: _attendanceDate, firstDate: DateTime(2020), lastDate: DateTime(2035)); if (picked != null && mounted) setState(() => _attendanceDate = picked); }, icon: const Icon(Icons.calendar_month), label: Text('Record date: ${DateFormat('yyyy-MM-dd').format(_attendanceDate)}')),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(value: _attendanceStatus, isExpanded: true, decoration: const InputDecoration(labelText: 'Attendance status', border: OutlineInputBorder()), items: statuses.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) => setState(() => _attendanceStatus = v ?? 'Present')),
        if (_attendanceStatus == 'Shift Change') ...[
          const SizedBox(height: 8),
          Row(children: [Expanded(child: DropdownButtonFormField<String>(value: _shiftFrom.isEmpty ? null : _shiftFrom, decoration: const InputDecoration(labelText: 'From shift', border: OutlineInputBorder()), items: ['A', 'B', 'C', 'Day'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) => setState(() => _shiftFrom = v ?? '')),), const SizedBox(width: 8), Expanded(child: DropdownButtonFormField<String>(value: _shiftTo.isEmpty ? null : _shiftTo, decoration: const InputDecoration(labelText: 'To shift', border: OutlineInputBorder()), items: ['A', 'B', 'C', 'Day'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) => setState(() => _shiftTo = v ?? '')))]),
        ],
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: _saveAttendanceRecord, icon: const Icon(Icons.save_outlined), label: const Text('Save attendance record')),
        if (_attendanceRows.isNotEmpty) ...[const SizedBox(height: 10), const Text('Recent records', style: TextStyle(fontWeight: FontWeight.w700)), ..._attendanceRows.take(5).map((r) => ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.circle, size: 9, color: AppColors.accent), title: Text('${r['attendance_date']} — ${r['status']}', style: const TextStyle(fontSize: 12)), subtitle: (r['status'] == 'Shift Change') ? Text('${r['shift_from']} → ${r['shift_to']}') : null))],
      ]),
    );
  }

  Widget _attendanceMetric(String label, String value, Color color) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(9)), child: Column(children: [Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16)), Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted))]));

  Widget _technicalKpiCard() {
    final total = _allPeriodReports.length;
    final pm = _allPeriodReports.where((r) => r.workType == WorkType.preventiveMaintenance || r.workType == WorkType.pmCleaning).length;
    final inspections = _allPeriodReports.where((r) => r.workType == WorkType.inspectionWork).length;
    final present = _attendanceSummary['Present'] ?? 0;
    final absent = _attendanceSummary['Absent'] ?? 0;
    final attendanceRecorded = present + absent;
    final attendanceRate = attendanceRecorded == 0 ? 0.0 : present * 100 / attendanceRecorded;
    final pmShare = total == 0 ? 0.0 : pm * 100 / total;
    final inspectionShare = total == 0 ? 0.0 : inspections * 100 / total;
    Widget metric(String title, String value, String note, IconData icon) => Expanded(child: Container(
      padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 18, color: AppColors.primary), const SizedBox(height: 5), Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primary)), Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)), Text(note, style: const TextStyle(fontSize: 9, color: AppColors.textMuted))]),
    ));
    return Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [Icon(Icons.analytics_outlined, color: AppColors.primary), SizedBox(width: 8), Text('Electrical Technician KPI Dashboard', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14))]),
      const SizedBox(height: 5),
      const Text('Calculated from recorded reports and attendance for the selected period. Work mix is an activity indicator, not a certified PM compliance measure.', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
      const SizedBox(height: 10),
      Row(children: [metric('Attendance', '${attendanceRate.round()}%', '$present / $attendanceRecorded recorded days', Icons.event_available), const SizedBox(width: 7), metric('Avg. job score', _averageWorkScore == null ? '—' : '${_averageWorkScore!.round()}%', 'Technician report ratings', Icons.speed)]),
      const SizedBox(height: 7),
      Row(children: [metric('PM work share', '${pmShare.round()}%', '$pm preventive / cleaning jobs', Icons.verified_user_outlined), const SizedBox(width: 7), metric('Inspection share', '${inspectionShare.round()}%', '$inspections inspection jobs', Icons.fact_check_outlined)]),
      const SizedBox(height: 7),
      Row(children: [metric('Jobs participated', '$total', 'Reports in selected period', Icons.handyman_outlined), const SizedBox(width: 7), metric('Shift changes', '${_attendanceSummary['Shift Change'] ?? 0}', 'Recorded shift transfers', Icons.swap_horiz)]),
      const SizedBox(height: 8),
      const Text('Recommended additional KPIs to record in future versions: LOTO compliance, near-miss reporting, first-time fix rate, PM schedule compliance, rework rate, emergency-work ratio, MTTR contribution and RCA closure. These are not calculated until their source data is captured.', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
    ]));
  }

  Future<void> _saveEvaluation() async {
    if (_selectedEmployee == null) return;
    setState(() => _savingEval = true);
    final nowStr = DateTime.now().toString().substring(0, 16);
    await DatabaseService.instance.saveEvaluation(
      EmployeeEvaluation(
        employeeCode: _selectedEmployee!.codeNo,
        score: _ratingScore,
        notes: _notesController.text.trim(),
        updatedAt: nowStr,
      ),
    );
    if (!mounted) return;
    setState(() {
      _savingEval = false;
      _evalSavedAt = nowStr;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primary,
        content: Text('Evaluation saved for ${_selectedEmployee!.name}.'),
      ),
    );
  }

  Future<void> _exportPdf({bool directWhatsApp = false}) async {
    if (_selectedEmployee == null) return;
    final eval = EmployeeEvaluation(
      employeeCode: _selectedEmployee!.codeNo,
      score: _ratingScore,
      notes: _notesController.text.trim(),
      updatedAt: _evalSavedAt ?? '',
    );
    final file = await PdfService.instance.generateEmployeeEvaluationPdf(
      employee: _selectedEmployee!,
      reports: _filteredReports,
      allEmployeeReports: _allPeriodReports,
      periodLabel: _periodLabel,
      filterWorkType: _filterWorkType,
      evaluation: eval,
    );
    if (!mounted) return;
    final msg =
        'Employee Evaluation — ${_selectedEmployee!.name} (Code: ${_selectedEmployee!.codeNo}) • $_periodLabel • ${_allPeriodReports.length} jobs.';
    if (directWhatsApp) {
      await PdfService.instance.sharePdfToWhatsApp(file, text: msg);
    } else {
      await showPdfActionsSheet(
        context,
        pdfFile: file,
        title: 'Evaluation: ${_selectedEmployee!.name}',
        shareMessage: msg,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = <WorkType, int>{};
    for (final wt in WorkType.values) {
      counts[wt] = 0;
    }
    for (final r in _allPeriodReports) {
      counts[r.workType] = (counts[r.workType] ?? 0) + 1;
    }
    final total = _allPeriodReports.length;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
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
                  'Employee Evaluation',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  'NCC • Performance & Work Type Analysis',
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
            onPressed: _selectedEmployee == null ? null : () => _exportPdf(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          // Employee Lookup Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Enter Employee Code (or SAP No.)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 135,
                      child: TextField(
                        controller: _codeController,
                        onChanged: _onCodeChanged,
                        decoration: InputDecoration(
                          labelText: 'Code / SAP',
                          hintText: 'e.g. 1157',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.badge_outlined, size: 18),
                        label: const Text('Browse Staff List'),
                        onPressed: _pickEmployee,
                      ),
                    ),
                  ],
                ),
                if (_selectedEmployee != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: AppColors.primary,
                          child: Text(
                            _selectedEmployee!.codeNo,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedEmployee!.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              Text(
                                [
                                  if (_selectedEmployee!.jobTitle.isNotEmpty)
                                    _selectedEmployee!.jobTitle,
                                  if (_selectedEmployee!.sapNo.isNotEmpty)
                                    'SAP: ${_selectedEmployee!.sapNo}',
                                  if (_selectedEmployee!.area.isNotEmpty)
                                    _selectedEmployee!.area,
                                ].join('  •  '),
                                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_codeController.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'No employee matched code "${_codeController.text.trim()}".',
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
                ],
              ],
            ),
          ),

          if (_selectedEmployee != null) ...[
            const SizedBox(height: 12),

            // Period Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _PeriodPreset.values.map((p) {
                  final selected = _period == p;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(p.label, style: const TextStyle(fontSize: 12)),
                      selected: selected,
                      selectedColor: AppColors.primary.withValues(alpha: 0.16),
                      onSelected: (_) => _selectPeriod(p),
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 10),

            // Summary KPI Row
            Row(
              children: [
                Expanded(child: StatTile(label: 'Total Participated', value: '$total', icon: Icons.work_history_outlined)),
                const SizedBox(width: 6),
                Expanded(child: StatTile(label: 'Filtered', value: '${_filteredReports.length}', icon: Icons.filter_alt_outlined, color: AppColors.accent)),
                const SizedBox(width: 6),
                Expanded(child: StatTile(label: 'Work Score', value: _averageWorkScore == null ? '—' : '${_averageWorkScore!.round()}%', icon: Icons.speed, color: const Color(0xFF0D9488))),
                const SizedBox(width: 6),
                Expanded(child: StatTile(label: 'Rating', value: _ratingScore > 0 ? '$_ratingScore / 5' : '—', icon: Icons.star_outline)),
              ],
            ),

            const SizedBox(height: 12),
            _attendanceCard(),
            const SizedBox(height: 10),
            _technicalKpiCard(),
            const SizedBox(height: 10),

            // Share PDF / WhatsApp Actions
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.whatsapp,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text(
                      'Send via WhatsApp',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => _exportPdf(directWhatsApp: true),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('PDF Options', style: TextStyle(fontSize: 13)),
                  onPressed: () => _exportPdf(directWhatsApp: false),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Work Type Breakdown (All 9 Required Categories — tap any row to filter!)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Work Type Breakdown (Tap to Filter)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (_filterWorkType != null)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () => _applyWorkTypeFilter(null),
                          child: const Text('Clear Filter', style: TextStyle(fontSize: 11.5)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...WorkType.values.map((wt) {
                    final c = counts[wt] ?? 0;
                    final frac = total == 0 ? 0.0 : c / total;
                    final isSelected = _filterWorkType == wt;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _applyWorkTypeFilter(isSelected ? null : wt),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: isSelected ? wt.color.withValues(alpha: 0.12) : null,
                          borderRadius: BorderRadius.circular(8),
                          border: isSelected ? Border.all(color: wt.color.withValues(alpha: 0.4)) : null,
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Icon(wt.icon, size: 15, color: wt.color),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${wt.labelEn}  •  ${wt.labelAr}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight:
                                          isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$c (${(frac * 100).toStringAsFixed(0)}%)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: c > 0 ? wt.color : AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: frac,
                                minHeight: 5,
                                backgroundColor: AppColors.bg,
                                valueColor: AlwaysStoppedAnimation<Color>(wt.color),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Supervisor Performance Evaluation Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Supervisor Evaluation',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const Spacer(),
                      if (_evalSavedAt != null && _evalSavedAt!.isNotEmpty)
                        Text(
                          'Saved $_evalSavedAt',
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      ...List.generate(5, (idx) {
                        final starVal = idx + 1;
                        return IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _ratingScore = starVal),
                          icon: Icon(
                            starVal <= _ratingScore ? Icons.star : Icons.star_border,
                            color: AppColors.accent,
                            size: 28,
                          ),
                        );
                      }),
                      const SizedBox(width: 6),
                      Text(
                        _ratingScore == 0 ? 'Tap to rate' : '$_ratingScore / 5',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _notesController,
                    textDirection: detectTextDirection(_notesController.text),
                    minLines: 2,
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Evaluation Notes (English / Arabic)',
                      hintText: 'Strengths, safety compliance, punctuality...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _savingEval
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: const Text(
                      'Save Evaluation',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: _savingEval ? null : _saveEvaluation,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Participated Reports List
            Text(
              'Participated Reports (${_filteredReports.length})${_filterWorkType != null ? " — ${_filterWorkType!.shortEn}" : ""}',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_filteredReports.isEmpty)
              EmptyStateCard(
                icon: Icons.assignment_late_outlined,
                title: 'No Matching Reports',
                subtitle:
                    'No archived maintenance reports found for ${_selectedEmployee!.name} with the current filter.',
              )
            else
              ..._filteredReports.map((r) => _buildParticipatedCard(r)),
          ] else ...[
            const SizedBox(height: 16),
            const EmptyStateCard(
              icon: Icons.analytics_outlined,
              title: 'Evaluate Maintenance Staff',
              subtitle:
                  'Enter an employee code (or browse the 32 staff list) to review all participated jobs, break down work across the 9 maintenance categories, save ratings, and export a PDF evaluation report.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildParticipatedCard(MaintenanceReport r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${r.reportDate}  •  #${r.dailySeq}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
              const Spacer(),
              WorkTypeBadge(workType: r.workType, compact: true),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${r.equipmentTag}  —  ${r.equipmentName}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              r.workDetails,
              textDirection: detectTextDirection(r.workDetails),
              style: const TextStyle(fontSize: 12.8, color: AppColors.textDark, height: 1.4),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: r.technicians.map((t) {
              final isTarget = _selectedEmployee != null &&
                  t.codeNo.toLowerCase() == _selectedEmployee!.codeNo.toLowerCase();
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isTarget
                      ? AppColors.primary.withValues(alpha: 0.14)
                      : AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isTarget ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: Text(
                  '[${t.codeNo}] ${t.name}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isTarget ? FontWeight.w700 : FontWeight.w500,
                    color: isTarget ? AppColors.primary : AppColors.textMuted,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
