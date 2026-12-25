import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/pdf_service.dart';
import '../widgets/common_widgets.dart';

class EquipmentHistoryScreen extends StatefulWidget {
  const EquipmentHistoryScreen({
    super.key,
    required this.equipmentList,
    required this.refreshToken,
  });

  final List<EquipmentItem> equipmentList;
  final int refreshToken;

  @override
  State<EquipmentHistoryScreen> createState() => _EquipmentHistoryScreenState();
}

class _EquipmentHistoryScreenState extends State<EquipmentHistoryScreen> {
  final _tagController = TextEditingController();
  EquipmentItem? _selectedEquipment;
  List<MaintenanceReport> _reports = [];
  Set<String> _reportedTags = {};
  WorkType? _filterWorkType;
  bool _loading = false;
  bool _showSpecs = false;

  @override
  void initState() {
    super.initState();
    _loadReportedTags();
  }

  @override
  void didUpdateWidget(covariant EquipmentHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadReportedTags();
      if (_selectedEquipment != null) {
        _loadEquipmentHistory(_selectedEquipment!.tag);
      }
    }
  }

  @override
  void dispose() {
    _tagController.dispose();
    super.dispose();
  }

  Future<void> _loadReportedTags() async {
    final tags = await DatabaseService.instance.getEquipmentTagsWithReports();
    if (!mounted) return;
    setState(() {
      _reportedTags = tags.map((e) => e.toLowerCase()).toSet();
    });
  }

  Future<void> _loadEquipmentHistory(String tag) async {
    setState(() => _loading = true);
    final reports = await DatabaseService.instance.getReportsByEquipmentTag(
      tag,
      workType: _filterWorkType,
    );
    if (!mounted) return;
    setState(() {
      _reports = reports;
      _loading = false;
    });
  }

  Future<void> _pickEquipment() async {
    final picked = await showEquipmentPickerSheet(
      context,
      equipmentList: widget.equipmentList,
      highlightedTags: _reportedTags,
    );
    if (picked != null) {
      setState(() {
        _selectedEquipment = picked;
        _tagController.text = picked.tag;
        _filterWorkType = null;
      });
      await _loadEquipmentHistory(picked.tag);
    }
  }

  void _onTagTyped(String val) {
    final q = val.trim().toLowerCase();
    EquipmentItem? match;
    for (final e in widget.equipmentList) {
      if (e.tag.toLowerCase() == q) {
        match = e;
        break;
      }
    }
    if (match != null) {
      setState(() => _selectedEquipment = match);
      _loadEquipmentHistory(match.tag);
    } else if (q.isEmpty) {
      setState(() {
        _selectedEquipment = null;
        _reports = [];
      });
    }
  }

  Future<void> _exportPdf({bool directWhatsApp = false}) async {
    if (_selectedEquipment == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an Equipment Tag first.')),
      );
      return;
    }
    final pdfFile = await PdfService.instance.generateEquipmentHistoryPdf(
      equipment: _selectedEquipment!,
      reports: _reports,
      filterWorkType: _filterWorkType,
    );
    if (!mounted) return;
    final msg =
        'Maintenance History — ${_selectedEquipment!.tag} (${_selectedEquipment!.description}): ${_reports.length} reports.';
    if (directWhatsApp) {
      await PdfService.instance.sharePdfToWhatsApp(pdfFile, text: msg);
    } else {
      await showPdfActionsSheet(
        context,
        pdfFile: pdfFile,
        title: 'Equipment History (${_selectedEquipment!.tag})',
        shareMessage: msg,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lastDate = _reports.isNotEmpty ? _reports.first.reportDate : '-';
    final topWork = _computeTopWorkType();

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
                  'Equipment History',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  'NCC • Search by Tag No. & Export PDF',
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
            onPressed: _selectedEquipment == null ? null : () => _exportPdf(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          // Selector Card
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
                  'Select Equipment Tag Number',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: TextField(
                        controller: _tagController,
                        onChanged: _onTagTyped,
                        decoration: InputDecoration(
                          labelText: 'Tag No.',
                          hintText: 'e.g. 1111AF1.M01',
                          isDense: true,
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search, color: AppColors.primary),
                            onPressed: _pickEquipment,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: InkWell(
                        onTap: _pickEquipment,
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Equipment Name',
                            filled: true,
                            fillColor: AppColors.bg,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            _selectedEquipment?.description ?? 'Tap to browse...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: _selectedEquipment != null
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: _selectedEquipment != null
                                  ? AppColors.textDark
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_selectedEquipment != null) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => setState(() => _showSpecs = !_showSpecs),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.memory, size: 16, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _selectedEquipment!.quickSpecSummary.isNotEmpty
                                      ? _selectedEquipment!.quickSpecSummary
                                      : 'Motor Specifications',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              Icon(
                                _showSpecs ? Icons.expand_less : Icons.expand_more,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                          if (_showSpecs) ...[
                            const Divider(height: 14),
                            Wrap(
                              spacing: 14,
                              runSpacing: 8,
                              children: [
                                _specPair('Type', _selectedEquipment!.type),
                                _specPair('Power (kW)', _selectedEquipment!.kw),
                                _specPair('Voltage (V)', _selectedEquipment!.voltage),
                                _specPair('Current (A)', _selectedEquipment!.amps),
                                _specPair('Speed (RPM)', _selectedEquipment!.rpm),
                                _specPair('Frame', _selectedEquipment!.frame),
                                _specPair('Make', _selectedEquipment!.make),
                                _specPair('DE Bearing', _selectedEquipment!.bearingDe),
                                _specPair('NDE Bearing', _selectedEquipment!.bearingNde),
                                _specPair('Grease', _selectedEquipment!.greaseType),
                                _specPair('Stock Qty', _selectedEquipment!.stockQty),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (_reportedTags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Recent:',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                      ..._reportedTags.take(5).map((lowerTag) {
                        final eq = widget.equipmentList.firstWhere(
                          (e) => e.tag.toLowerCase() == lowerTag,
                          orElse: () => EquipmentItem(tag: lowerTag.toUpperCase(), description: ''),
                        );
                        return ActionChip(
                          label: Text(eq.tag, style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() {
                              _selectedEquipment = eq;
                              _tagController.text = eq.tag;
                              _filterWorkType = null;
                            });
                            _loadEquipmentHistory(eq.tag);
                          },
                        );
                      }),
                    ],
                  ),
                ],
              ],
            ),
          ),

          if (_selectedEquipment != null) ...[
            const SizedBox(height: 12),

            // Summary Stats
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Total Reports',
                    value: '${_reports.length}',
                    icon: Icons.assignment_turned_in_outlined,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    label: 'Last Date',
                    value: lastDate,
                    icon: Icons.event,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    label: 'Top Work',
                    value: topWork,
                    icon: Icons.build_outlined,
                    color: const Color(0xFF0D9488),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // WhatsApp & PDF Share Action Bar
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

            const SizedBox(height: 10),

            // Work Type Filter
            DropdownButtonFormField<WorkType?>(
              initialValue: _filterWorkType,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Filter by Work Type',
                filled: true,
                fillColor: AppColors.surface,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: [
                const DropdownMenuItem<WorkType?>(
                  value: null,
                  child: Text('All Work Types'),
                ),
                ...WorkType.values.map(
                  (wt) => DropdownMenuItem<WorkType?>(
                    value: wt,
                    child: Text(
                      '${wt.labelEn}  •  ${wt.labelAr}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
              onChanged: (wt) {
                setState(() => _filterWorkType = wt);
                _loadEquipmentHistory(_selectedEquipment!.tag);
              },
            ),

            const SizedBox(height: 12),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_reports.isEmpty)
              EmptyStateCard(
                icon: Icons.history,
                title: 'No Maintenance History Found',
                subtitle:
                    'No archived reports match ${_selectedEquipment!.tag}${_filterWorkType != null ? " with this work type" : ""}.',
              )
            else
              ..._reports.map((r) => _buildHistoryCard(r)),
          ] else ...[
            const SizedBox(height: 16),
            const EmptyStateCard(
              icon: Icons.precision_manufacturing_outlined,
              title: 'Select an Equipment Tag',
              subtitle:
                  'Choose a motor or equipment tag from the cement plant list (588 tags) to review its full maintenance log and share a PDF report on WhatsApp.',
            ),
          ],
        ],
      ),
    );
  }

  String _computeTopWorkType() {
    if (_reports.isEmpty) return '-';
    final map = <WorkType, int>{};
    for (final r in _reports) {
      map[r.workType] = (map[r.workType] ?? 0) + 1;
    }
    final sorted = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key.shortEn;
  }

  Widget _specPair(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(MaintenanceReport r) {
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
              const Icon(Icons.calendar_today, size: 14, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                '${r.reportDate}  •  #${r.dailySeq}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const Spacer(),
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
              textDirection: detectTextDirection(r.workDetails),
              style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.45),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Performed By:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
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
                  '[${t.codeNo}] ${t.name}${t.jobTitle.isNotEmpty ? " • ${t.jobTitle}" : ""}',
                  style: const TextStyle(
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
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
