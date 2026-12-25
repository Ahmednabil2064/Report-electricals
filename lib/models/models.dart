import 'package:material_ui/material_ui.dart';

enum WorkType {
  rewindingWorkshop(
    key: 'rewinding_workshop',
    labelEn: 'Rewinding Workshop Work',
    labelAr: 'عمل في ورشة اللف',
    shortEn: 'Rewinding',
    colorHex: 0xFF7C3AED,
    icon: Icons.electrical_services,
  ),
  bearingReplacement(
    key: 'bearing_replacement',
    labelEn: 'Bearing Replacement',
    labelAr: 'عمل تغير بيرنج',
    shortEn: 'Bearing',
    colorHex: 0xFFEA580C,
    icon: Icons.settings_suggest,
  ),
  preventiveMaintenance(
    key: 'preventive_maintenance',
    labelEn: 'Preventive Maintenance',
    labelAr: 'عمل صيانه وقائية',
    shortEn: 'PM Work',
    colorHex: 0xFF0284C7,
    icon: Icons.verified_user_outlined,
  ),
  pmCleaning(
    key: 'pm_cleaning',
    labelEn: 'PM Cleaning',
    labelAr: 'عمل نظافة صيانه وقائية',
    shortEn: 'PM Cleaning',
    colorHex: 0xFF0D9488,
    icon: Icons.cleaning_services_outlined,
  ),
  specializedWork(
    key: 'specialized_work',
    labelEn: 'Specialized / Quality Work',
    labelAr: 'عمل نوعي',
    shortEn: 'Specialized',
    colorHex: 0xFFBE185D,
    icon: Icons.workspace_premium_outlined,
  ),
  installationWork(
    key: 'installation_work',
    labelEn: 'Installation Work',
    labelAr: 'اعمال تركيبات',
    shortEn: 'Installation',
    colorHex: 0xFF4F46E5,
    icon: Icons.build_circle_outlined,
  ),
  lightingWork(
    key: 'lighting_work',
    labelEn: 'Lighting Work',
    labelAr: 'اعمال اناره',
    shortEn: 'Lighting',
    colorHex: 0xFFD97706,
    icon: Icons.lightbulb_outline,
  ),
  motorWorks(
    key: 'motor_works',
    labelEn: 'Motor Works',
    labelAr: 'اعمال محركات',
    shortEn: 'Motors',
    colorHex: 0xFF1E3A5F,
    icon: Icons.precision_manufacturing_outlined,
  ),
  shiftCoverage(
    key: 'shift_coverage',
    labelEn: 'Shift Work Coverage',
    labelAr: 'تغطية العمل في الورديات',
    shortEn: 'Shift Coverage',
    colorHex: 0xFF0891B2,
    icon: Icons.groups_2_outlined,
  ),
  inspectionWork(
    key: 'inspection_work',
    labelEn: 'Inspection Work',
    labelAr: 'اعمال فحص',
    shortEn: 'Inspection',
    colorHex: 0xFF15803D,
    icon: Icons.fact_check_outlined,
  );

  const WorkType({
    required this.key,
    required this.labelEn,
    required this.labelAr,
    required this.shortEn,
    required this.colorHex,
    required this.icon,
  });

  final String key;
  final String labelEn;
  final String labelAr;
  final String shortEn;
  final int colorHex;
  final IconData icon;

  Color get color => Color(colorHex);

  String get displayLabel => '$labelEn ($labelAr)';

  static WorkType fromKey(String key) {
    return WorkType.values.firstWhere(
      (e) => e.key == key || e.labelEn.toLowerCase() == key.toLowerCase() || e.labelAr == key,
      orElse: () => WorkType.preventiveMaintenance,
    );
  }
}

class EquipmentItem {
  const EquipmentItem({
    required this.tag,
    required this.description,
    this.type = '',
    this.kw = '',
    this.rpm = '',
    this.amps = '',
    this.voltage = '',
    this.frame = '',
    this.bearingDe = '',
    this.bearingNde = '',
    this.greaseType = '',
    this.make = '',
    this.stockQty = '',
    this.notes = '',
  });

  final String tag;
  final String description;
  final String type;
  final String kw;
  final String rpm;
  final String amps;
  final String voltage;
  final String frame;
  final String bearingDe;
  final String bearingNde;
  final String greaseType;
  final String make;
  final String stockQty;
  final String notes;

  factory EquipmentItem.fromMap(Map<String, dynamic> map) {
    return EquipmentItem(
      tag: (map['tag'] ?? '').toString().trim(),
      description: (map['description'] ?? '').toString().trim(),
      type: (map['type'] ?? '').toString().trim(),
      kw: (map['kw'] ?? '').toString().trim(),
      rpm: (map['rpm'] ?? '').toString().trim(),
      amps: (map['amps'] ?? '').toString().trim(),
      voltage: (map['voltage'] ?? '').toString().trim(),
      frame: (map['frame'] ?? '').toString().trim(),
      bearingDe: (map['bearingDe'] ?? map['bearing_de'] ?? '').toString().trim(),
      bearingNde: (map['bearingNde'] ?? map['bearing_nde'] ?? '').toString().trim(),
      greaseType: (map['greaseType'] ?? map['grease_type'] ?? '').toString().trim(),
      make: (map['make'] ?? '').toString().trim(),
      stockQty: (map['stockQty'] ?? map['stock_qty'] ?? '').toString().trim(),
      notes: (map['notes'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'tag': tag,
      'description': description,
      'type': type,
      'kw': kw,
      'rpm': rpm,
      'amps': amps,
      'voltage': voltage,
      'frame': frame,
      'bearing_de': bearingDe,
      'bearing_nde': bearingNde,
      'grease_type': greaseType,
      'make': make,
      'stock_qty': stockQty,
      'notes': notes,
    };
  }

  String get quickSpecSummary {
    final parts = <String>[];
    if (kw.isNotEmpty) parts.add('$kw kW');
    if (voltage.isNotEmpty) parts.add('${voltage}V');
    if (rpm.isNotEmpty) parts.add('$rpm RPM');
    if (bearingDe.isNotEmpty) parts.add('DE: $bearingDe');
    return parts.join(' • ');
  }
}

class Employee {
  const Employee({
    required this.codeNo,
    this.sapNo = '',
    required this.name,
    this.jobTitle = '',
    this.area = '',
  });

  final String codeNo;
  final String sapNo;
  final String name;
  final String jobTitle;
  final String area;

  factory Employee.fromMap(Map<String, dynamic> map) {
    return Employee(
      codeNo: (map['codeNo'] ?? map['code_no'] ?? '').toString().trim(),
      sapNo: (map['sapNo'] ?? map['sap_no'] ?? '').toString().trim(),
      name: (map['name'] ?? '').toString().trim(),
      jobTitle: (map['jobTitle'] ?? map['job_title'] ?? '').toString().trim(),
      area: (map['area'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'code_no': codeNo,
      'sap_no': sapNo,
      'name': name,
      'job_title': jobTitle,
      'area': area,
    };
  }
}

class ReportTechnician {
  const ReportTechnician({
    required this.codeNo,
    this.sapNo = '',
    required this.name,
    this.jobTitle = '',
    this.performanceScore = 100,
  });

  final String codeNo;
  final String sapNo;
  final String name;
  final String jobTitle;
  final int performanceScore;

  factory ReportTechnician.fromEmployee(Employee emp) {
    return ReportTechnician(
      codeNo: emp.codeNo,
      sapNo: emp.sapNo,
      name: emp.name,
      jobTitle: emp.jobTitle,
      performanceScore: 100,
    );
  }

  factory ReportTechnician.fromMap(Map<String, dynamic> map) {
    return ReportTechnician(
      codeNo: (map['code_no'] ?? map['codeNo'] ?? '').toString().trim(),
      sapNo: (map['sap_no'] ?? map['sapNo'] ?? '').toString().trim(),
      name: (map['name'] ?? '').toString().trim(),
      jobTitle: (map['job_title'] ?? map['jobTitle'] ?? '').toString().trim(),
      performanceScore: int.tryParse('${map['performance_score'] ?? 100}') ?? 100,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code_no': codeNo,
      'sap_no': sapNo,
      'name': name,
      'job_title': jobTitle,
      'performance_score': performanceScore,
    };
  }
}

class MaintenanceReport {
  const MaintenanceReport({
    this.id,
    required this.reportDate,
    required this.dailySeq,
    required this.equipmentTag,
    required this.equipmentName,
    required this.workType,
    required this.workDetails,
    required this.technicians,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String reportDate; // YYYY-MM-DD
  final int dailySeq; // 1..10
  final String equipmentTag;
  final String equipmentName;
  final WorkType workType;
  final String workDetails;
  final List<ReportTechnician> technicians;
  final String createdAt;
  final String updatedAt;

  MaintenanceReport copyWith({
    int? id,
    String? reportDate,
    int? dailySeq,
    String? equipmentTag,
    String? equipmentName,
    WorkType? workType,
    String? workDetails,
    List<ReportTechnician>? technicians,
    String? createdAt,
    String? updatedAt,
  }) {
    return MaintenanceReport(
      id: id ?? this.id,
      reportDate: reportDate ?? this.reportDate,
      dailySeq: dailySeq ?? this.dailySeq,
      equipmentTag: equipmentTag ?? this.equipmentTag,
      equipmentName: equipmentName ?? this.equipmentName,
      workType: workType ?? this.workType,
      workDetails: workDetails ?? this.workDetails,
      technicians: technicians ?? this.technicians,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class EmployeeEvaluation {
  const EmployeeEvaluation({
    required this.employeeCode,
    required this.score,
    required this.notes,
    required this.updatedAt,
  });

  final String employeeCode;
  final int score; // 1..5
  final String notes;
  final String updatedAt;

  factory EmployeeEvaluation.fromMap(Map<String, dynamic> map) {
    return EmployeeEvaluation(
      employeeCode: (map['employee_code'] ?? map['employeeCode'] ?? '').toString().trim(),
      score: (map['score'] as int?) ?? int.tryParse('${map['score']}') ?? 0,
      notes: (map['notes'] ?? '').toString(),
      updatedAt: (map['updated_at'] ?? map['updatedAt'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'employee_code': employeeCode,
      'score': score,
      'notes': notes,
      'updated_at': updatedAt,
    };
  }
}

bool containsArabic(String text) {
  return RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]')
      .hasMatch(text);
}

TextDirection detectTextDirection(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x0600 && rune <= 0x06FF) ||
        (rune >= 0x0750 && rune <= 0x077F) ||
        (rune >= 0x08A0 && rune <= 0x08FF) ||
        (rune >= 0xFB50 && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((rune >= 0x0041 && rune <= 0x005A) || (rune >= 0x0061 && rune <= 0x007A)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}
