import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/models/biomarker_model.dart';
import '../../data/repositories/medical_vault_repository.dart';

class AddBiomarkerBottomSheet extends ConsumerStatefulWidget {
  final FutureOr<void> Function(List<BiomarkerModel>) onSave;
  final FutureOr<void> Function(List<BiomarkerModel>, DateTime)? onSaveWithDate;
  final String? initialName;
  final String? initialUnit;
  final double? initialRangeLow;
  final double? initialRangeHigh;
  final bool lockMetric;
  final bool showDatePicker;

  const AddBiomarkerBottomSheet({
    super.key,
    required this.onSave,
    this.onSaveWithDate,
    this.initialName,
    this.initialUnit,
    this.initialRangeLow,
    this.initialRangeHigh,
    this.lockMetric = false,
    this.showDatePicker = false,
  });

  static Future<void> show(
    BuildContext context,
    FutureOr<void> Function(List<BiomarkerModel>) onSave, {
    FutureOr<void> Function(List<BiomarkerModel>, DateTime)? onSaveWithDate,
    String? initialName,
    String? initialUnit,
    double? initialRangeLow,
    double? initialRangeHigh,
    bool lockMetric = false,
    bool showDatePicker = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: AddBiomarkerBottomSheet(
          onSave: onSave,
          onSaveWithDate: onSaveWithDate,
          initialName: initialName,
          initialUnit: initialUnit,
          initialRangeLow: initialRangeLow,
          initialRangeHigh: initialRangeHigh,
          lockMetric: lockMetric,
          showDatePicker: showDatePicker,
        ),
      ),
    );
  }

  @override
  ConsumerState<AddBiomarkerBottomSheet> createState() =>
      _AddBiomarkerBottomSheetState();
}

class _AddBiomarkerBottomSheetState
    extends ConsumerState<AddBiomarkerBottomSheet> {
  bool _isNumeric = true;
  bool _isAbnormal = false;
  bool _isSaving = false;
  bool _showQuickRangeFields = false;
  String? _selectedDictId;
  DateTime _selectedDate = DateTime.now();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _valueController = TextEditingController();
  final TextEditingController _diastolicController = TextEditingController();
  final TextEditingController _unitController = TextEditingController();
  final TextEditingController _rangeLowController = TextEditingController();
  final TextEditingController _rangeHighController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();

  final Map<String, String?> _localCommonBiomarkers = {
    // Vitals
    'Heart Rate': 'bpm',
    'Blood Pressure': 'mmHg',
    'Blood Pressure (BP)': 'mmHg',
    'BP (Systolic)': 'mmHg',
    'BP (Diastolic)': 'mmHg',
    'Blood Pressure (Systolic)': 'mmHg',
    'Blood Pressure (Diastolic)': 'mmHg',
    'Weight': 'kg',
    'Height': 'cm',
    'BMI': 'kg/m²',
    'Temperature': '°F',
    'Oxygen Saturation (SpO2)': '%',
    'Respiratory Rate': 'breaths/min',

    // Complete Blood Count (CBC)
    'Hemoglobin': 'g/dL',
    'Hematocrit': '%',
    'Red Blood Cell Count (RBC)': 'millions/µL',
    'White Blood Cell Count (WBC)': 'cells/mcL',
    'Platelet Count': 'thousands/µL',
    'Mean Corpuscular Volume (MCV)': 'fL',
    'Mean Corpuscular Hemoglobin (MCH)': 'pg',
    'Mean Corpuscular Hemoglobin Concentration (MCHC)': 'g/dL',
    'Red Cell Distribution Width (RDW)': '%',
    'Neutrophils': '%',
    'Lymphocytes': '%',
    'Monocytes': '%',
    'Eosinophils': '%',
    'Basophils': '%',

    // Comprehensive Metabolic Panel (CMP)
    'Glucose': 'mg/dL',
    'Sugar Level': 'mg/dL',
    'Blood Sugar': 'mg/dL',
    'Glucose (Fasting)': 'mg/dL',
    'Glucose (Postprandial)': 'mg/dL',
    'Calcium': 'mg/dL',
    'Sodium': 'mEq/L',
    'Potassium': 'mEq/L',
    'Chloride': 'mEq/L',
    'Carbon Dioxide (CO2)': 'mEq/L',
    'Blood Urea Nitrogen (BUN)': 'mg/dL',
    'Creatinine': 'mg/dL',
    'BUN/Creatinine Ratio': null,
    'Estimated Glomerular Filtration Rate (eGFR)': 'mL/min/1.73m²',

    // Liver Function Test (LFT)
    'Alkaline Phosphatase (ALP)': 'U/L',
    'Alanine Aminotransferase (ALT/SGPT)': 'U/L',
    'Aspartate Aminotransferase (AST/SGOT)': 'U/L',
    'Total Bilirubin': 'mg/dL',
    'Direct Bilirubin': 'mg/dL',
    'Indirect Bilirubin': 'mg/dL',
    'Total Protein': 'g/dL',
    'Albumin': 'g/dL',
    'Globulin': 'g/dL',
    'Albumin/Globulin (A/G) Ratio': null,
    'Gamma-Glutamyl Transferase (GGT)': 'U/L',

    // Lipid Profile
    'Total Cholesterol': 'mg/dL',
    'High-Density Lipoprotein (HDL)': 'mg/dL',
    'Low-Density Lipoprotein (LDL)': 'mg/dL',
    'Triglycerides': 'mg/dL',
    'Very Low-Density Lipoprotein (VLDL)': 'mg/dL',
    'Cholesterol/HDL Ratio': null,

    // Thyroid Profile
    'Thyroid Stimulating Hormone (TSH)': 'mIU/L',
    'Free T4': 'ng/dL',
    'Free T3': 'pg/mL',
    'Total T4': 'µg/dL',
    'Total T3': 'ng/dL',

    // Diabetic Screen
    'Hemoglobin A1C (HbA1c)': '%',
    'Average Blood Glucose (eAG)': 'mg/dL',
    'Fasting Insulin': 'µIU/mL',

    // Iron Studies & Anemia
    'Iron': 'µg/dL',
    'Total Iron Binding Capacity (TIBC)': 'µg/dL',
    'Ferritin': 'ng/mL',
    'Transferrin': 'mg/dL',
    'Transferrin Saturation': '%',

    // Vitamins & Minerals
    'Vitamin B12': 'pg/mL',
    'Vitamin D, 25-Hydroxy': 'ng/mL',
    'Folate (Folic Acid)': 'ng/mL',
    'Magnesium': 'mg/dL',
    'Phosphorus': 'mg/dL',

    // Inflammatory & Cardiac Markers
    'C-Reactive Protein (hs-CRP)': 'mg/L',
    'Erythrocyte Sedimentation Rate (ESR)': 'mm/hr',
    'Homocysteine': 'µmol/L',
    'Uric Acid': 'mg/dL',
    'Creatine Kinase (CK)': 'U/L',

    // Urinalysis
    'Urine Specific Gravity': null,
    'Urine pH': null,
    'Urine Protein': 'mg/dL',
    'Urine Glucose': 'mg/dL',
    'Urine Ketones': 'mg/dL',
    'Urine Bilirubin': null,
    'Urine Urobilinogen': 'mg/dL',
    'Urine Leukocytes': 'cells/HPF',
    'Urine Nitrite': null,
    'Urine RBC': 'cells/HPF',

    // Common Text/Imaging Findings
    'Ultrasound Findings': null,
    'X-Ray Findings': null,
    'MRI Impressions': null,
    'CT Scan Impressions': null,
    'ECG/EKG Notes': null,
  };

  String _formatEditableRange(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialName != null) {
      _nameController.text = widget.initialName!;
    }
    if (widget.initialUnit != null && widget.initialUnit!.trim().isNotEmpty) {
      _unitController.text = widget.initialUnit!.trim();
    } else if (_isDualBP) {
      _unitController.text = 'mmHg';
    }
    if (widget.initialRangeLow != null) {
      _rangeLowController.text = _formatEditableRange(widget.initialRangeLow!);
    }
    if (widget.initialRangeHigh != null) {
      _rangeHighController.text = _formatEditableRange(
        widget.initialRangeHigh!,
      );
    }
    _nameController.addListener(_onInputChanged);
    _valueController.addListener(_onInputChanged);
    _diastolicController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onInputChanged);
    _valueController.removeListener(_onInputChanged);
    _diastolicController.removeListener(_onInputChanged);
    _nameController.dispose();
    _valueController.dispose();
    _diastolicController.dispose();
    _unitController.dispose();
    _rangeLowController.dispose();
    _rangeHighController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  bool get _isDualBP {
    final name = _nameController.text.trim().toLowerCase();
    return name == 'blood pressure' ||
        name == 'blood pressure (bp)' ||
        name == 'bp' ||
        name == 'bp (combined)';
  }

  bool get _canSubmit {
    if (_isSaving) return false;
    if (_nameController.text.trim().isEmpty) return false;
    if (_isDualBP) {
      final sys = double.tryParse(_valueController.text.trim());
      final dia = double.tryParse(_diastolicController.text.trim());
      return sys != null && dia != null && sys > 0 && dia > 0;
    }
    final val = _valueController.text.trim();
    if (_isNumeric) {
      return double.tryParse(val) != null;
    }
    return val.isNotEmpty;
  }

  Future<Iterable<BiomarkerTemplate>> _searchBiomarkers(String query) async {
    if (query.isEmpty) return const Iterable<BiomarkerTemplate>.empty();

    final queryLower = query.toLowerCase();
    final localMatches = _localCommonBiomarkers.keys
        .where((b) => b.toLowerCase().contains(queryLower))
        .toList();

    final localTemplates = localMatches
        .map(
          (name) =>
              BiomarkerTemplate(name: name, unit: _localCommonBiomarkers[name]),
        )
        .toList();

    if (query.length < 3 && localTemplates.isNotEmpty) {
      return localTemplates;
    }

    try {
      final repo = ref.read(medicalVaultRepositoryProvider);
      final remoteResults = await repo.searchBiomarkerDictionary(query);

      final seen = <String>{};
      final combined = <BiomarkerTemplate>[];
      for (final t in localTemplates) {
        if (seen.add(t.name)) combined.add(t);
      }
      for (final t in remoteResults) {
        if (seen.add(t.name)) combined.add(t);
      }
      return combined.take(15);
    } catch (_) {
      return localTemplates;
    }
  }

  Future<void> _pickDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
        );
      });
    }
  }

  String _formatDateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(date);
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    HapticFeedback.mediumImpact();

    final name = _nameController.text.trim();
    final List<BiomarkerModel> metrics;

    if (_isDualBP) {
      final sysVal = double.tryParse(_valueController.text.trim());
      final diaVal = double.tryParse(_diastolicController.text.trim());
      if (sysVal == null || diaVal == null) return;

      final unit = _unitController.text.trim().isEmpty
          ? 'mmHg'
          : _unitController.text.trim();

      metrics = [
        BiomarkerModel(
          id: const Uuid().v4(),
          rawName: 'Blood Pressure (Systolic)',
          rawUnit: unit,
          resultType: 'numeric',
          valueNumeric: sysVal,
          isAbnormal: _isAbnormal,
        ),
        BiomarkerModel(
          id: const Uuid().v4(),
          rawName: 'Blood Pressure (Diastolic)',
          rawUnit: unit,
          resultType: 'numeric',
          valueNumeric: diaVal,
          isAbnormal: _isAbnormal,
        ),
      ];
    } else {
      final valText = _valueController.text.trim();
      double? numVal;
      String? textVal;

      if (_isNumeric) {
        numVal = double.tryParse(valText);
        if (numVal == null) return;
      } else {
        textVal = valText;
        if (textVal.isEmpty) return;
      }

      final rangeLow = _isNumeric
          ? double.tryParse(_rangeLowController.text.trim())
          : null;
      final rangeHigh = _isNumeric
          ? double.tryParse(_rangeHighController.text.trim())
          : null;

      metrics = [
        BiomarkerModel(
          id: const Uuid().v4(),
          rawName: name,
          resultType: _isNumeric ? 'numeric' : 'text',
          valueNumeric: numVal,
          valueText: textVal,
          rawUnit: _isNumeric && _unitController.text.trim().isNotEmpty
              ? _unitController.text.trim()
              : null,
          isAbnormal: _isAbnormal,
          aiPredictedStandardName: name,
          dictionaryId: _selectedDictId,
          referenceRangeLow: rangeLow,
          referenceRangeHigh: rangeHigh,
        ),
      ];
    }

    setState(() => _isSaving = true);
    try {
      if (widget.onSaveWithDate != null) {
        await widget.onSaveWithDate!(metrics, _selectedDate);
      } else {
        await widget.onSave(metrics);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save reading: $e')),
        );
      }
    }
  }

  Widget _buildRoundedField({
    required TextEditingController controller,
    required String hint,
    String? label,
    String? suffixText,
    TextInputType? keyboardType,
    int maxLines = 1,
    int? minLines,
    bool autofocus = false,
    FocusNode? focusNode,
    TextAlign textAlign = TextAlign.start,
    TextStyle? textStyle,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.09,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          keyboardType: keyboardType,
          maxLines: maxLines,
          minLines: minLines,
          textAlign: textAlign,
          style:
              textStyle ??
              theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: hint,
            suffixText: suffixText,
            suffixStyle: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
            hintStyle: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            filled: true,
            fillColor: isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
                : theme.colorScheme.surfaceContainerLow,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: hairline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: hairline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: theme.colorScheme.primary.withValues(alpha: 0.7),
                width: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );
    final bool isQuickMode = widget.lockMetric && widget.initialName != null;
    final String displayUnit = _unitController.text.trim();

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isQuickMode
                          ? 'Log ${widget.initialName}'
                          : 'Add Metric',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  if (!isQuickMode) ...[
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? theme.scaffoldBackgroundColor.withValues(
                                alpha: 0.65,
                              )
                            : theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ModePill(
                            label: 'Number',
                            selected: _isNumeric,
                            onTap: () => setState(() {
                              _isNumeric = true;
                              _valueController.clear();
                            }),
                          ),
                          _ModePill(
                            label: 'Text',
                            selected: !_isNumeric,
                            onTap: () => setState(() {
                              _isNumeric = false;
                              _valueController.clear();
                            }),
                          ),
                        ],
                      ),
                    ),
                  ] else
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 18),

              // Metric Name Autocomplete (only in full Add Metric mode)
              if (!isQuickMode) ...[
                RawAutocomplete<BiomarkerTemplate>(
                  textEditingController: _nameController,
                  focusNode: _nameFocusNode,
                  displayStringForOption: (option) => option.name,
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    return _searchBiomarkers(textEditingValue.text);
                  },
                  onSelected: (BiomarkerTemplate selection) {
                    _nameController.text = selection.name;
                    _selectedDictId = selection.id;
                    final unit = selection.unit;
                    if (unit != null) {
                      _unitController.text = unit;
                    }
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) {
                        return _buildRoundedField(
                          controller: controller,
                          focusNode: focusNode,
                          label: 'Metric Name',
                          hint: 'e.g. Hemoglobin, Vitamin D, BP',
                        );
                      },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Material(
                          elevation: 8,
                          borderRadius: BorderRadius.circular(16),
                          color: theme.colorScheme.surface,
                          clipBehavior: Clip.antiAlias,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: hairline),
                            ),
                            constraints: BoxConstraints(
                              maxHeight: 190,
                              maxWidth: MediaQuery.sizeOf(context).width - 44,
                            ),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final option = options.elementAt(index);
                                return InkWell(
                                  onTap: () => onSelected(option),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            option.name,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        if (option.unit != null)
                                          Text(
                                            option.unit!,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
              ],

              // Primary Value Input(s)
              if (_isDualBP)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: _buildRoundedField(
                        controller: _valueController,
                        label: 'Systolic',
                        hint: '120',
                        autofocus: isQuickMode,
                        textAlign: TextAlign.center,
                        textStyle: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                      child: Text(
                        '/',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _buildRoundedField(
                        controller: _diastolicController,
                        label: 'Diastolic',
                        hint: '80',
                        textAlign: TextAlign.center,
                        textStyle: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 2, 16),
                      child: Text(
                        displayUnit.isEmpty ? 'mmHg' : displayUnit,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              else if (_isNumeric && isQuickMode)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildRoundedField(
                      controller: _valueController,
                      label: 'Reading',
                      hint: 'Enter value',
                      suffixText: displayUnit.isEmpty ? null : displayUnit,
                      autofocus: true,
                      textStyle: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (!_showQuickRangeFields)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _showQuickRangeFields = true),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.tune_rounded,
                                  size: 14,
                                  color: primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  (_rangeLowController.text.trim().isNotEmpty ||
                                          _rangeHighController.text
                                              .trim()
                                              .isNotEmpty)
                                      ? 'Normal range: ${_rangeLowController.text.trim().isEmpty ? '–' : _rangeLowController.text.trim()} to ${_rangeHighController.text.trim().isEmpty ? '–' : _rangeHighController.text.trim()} · Edit'
                                      : 'Set normal range (optional)',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _buildRoundedField(
                              controller: _rangeLowController,
                              label: 'Min Normal',
                              hint: 'e.g. 12.0',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildRoundedField(
                              controller: _rangeHighController,
                              label: 'Max Normal',
                              hint: 'e.g. 16.0',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                            ),
                          ),
                        ],
                      ),
                  ],
                )
              else if (_isNumeric)
                Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _buildRoundedField(
                            controller: _valueController,
                            label: 'Value',
                            hint: 'e.g. 14.5',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: _buildRoundedField(
                            controller: _unitController,
                            label: 'Unit',
                            hint: 'g/dL',
                            keyboardType: TextInputType.text,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _buildRoundedField(
                            controller: _rangeLowController,
                            label: 'Min Normal (Optional)',
                            hint: 'e.g. 12.0',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildRoundedField(
                            controller: _rangeHighController,
                            label: 'Max Normal (Optional)',
                            hint: 'e.g. 16.0',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              else
                _buildRoundedField(
                  controller: _valueController,
                  label: 'Finding / Note',
                  hint: 'Enter finding or observation...',
                  maxLines: 4,
                  minLines: 2,
                ),

              // Compact Date Row (for standalone vital/metric logging)
              if (widget.showDatePicker || widget.onSaveWithDate != null) ...[
                const SizedBox(height: 14),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? theme.scaffoldBackgroundColor.withValues(
                                alpha: 0.65,
                              )
                            : theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: hairline),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 16,
                            color: primary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Date',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _formatDateLabel(_selectedDate),
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],

              // Subtle Elevated / Out-of-range Toggle
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
                      : theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: hairline),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isAbnormal
                            ? coral
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.35,
                              ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Flag as out of range',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: _isAbnormal,
                      activeTrackColor: coral.withValues(alpha: 0.45),
                      activeThumbColor: coral,
                      onChanged: (val) => setState(() => _isAbnormal = val),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Warm-Gold Gradient CTA with clear disabled & loading states
              _GradientActionButton(
                label: isQuickMode ? 'Save Reading' : 'Save Metric',
                enabled: _canSubmit,
                isLoading: _isSaving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          gradient: selected ? AppTheme.primaryGradient(context) : null,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }
}

class _GradientActionButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool isLoading;
  final VoidCallback onPressed;

  const _GradientActionButton({
    required this.label,
    required this.enabled,
    required this.isLoading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final active = enabled && !isLoading;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(100),
      child: Ink(
        height: 52,
        decoration: BoxDecoration(
          gradient: active ? AppTheme.primaryGradient(context) : null,
          color: active
              ? null
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.10 : 0.08,
                ),
          borderRadius: BorderRadius.circular(100),
        ),
        child: InkWell(
          onTap: active ? onPressed : null,
          borderRadius: BorderRadius.circular(100),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: AppLoader.small(),
                  )
                : Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: active
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface.withValues(alpha: 0.38),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
