import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/models/biomarker_model.dart';
import '../../data/repositories/medical_vault_repository.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/trends_provider.dart';

class EditBiomarkerBottomSheet extends ConsumerStatefulWidget {
  final BiomarkerModel primaryBiomarker;
  final BiomarkerModel? secondaryBiomarker;

  const EditBiomarkerBottomSheet({
    super.key,
    required this.primaryBiomarker,
    this.secondaryBiomarker,
  });

  static Future<void> show(
    BuildContext context,
    BiomarkerModel primary,
    BiomarkerModel? secondary,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: EditBiomarkerBottomSheet(
          primaryBiomarker: primary,
          secondaryBiomarker: secondary,
        ),
      ),
    );
  }

  @override
  ConsumerState<EditBiomarkerBottomSheet> createState() =>
      _EditBiomarkerBottomSheetState();
}

class _EditBiomarkerBottomSheetState
    extends ConsumerState<EditBiomarkerBottomSheet> {
  late final String _displayName;
  late final TextEditingController _valueController;
  late final TextEditingController _diastolicController;
  late final TextEditingController _rangeLowController;
  late final TextEditingController _rangeHighController;
  late final String _unit;
  bool _isAbnormal = false;
  bool _isSaving = false;

  bool get _isDualBP => widget.secondaryBiomarker != null;

  String _formatEditableNumber(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }

  @override
  void initState() {
    super.initState();

    _displayName = _isDualBP
        ? 'Blood Pressure'
        : (widget.primaryBiomarker.aiPredictedStandardName ??
              widget.primaryBiomarker.rawName);

    // Preserves decimals (e.g. 68.5 kg, 98.6 °F, 5.6% HbA1c) without truncating!
    _valueController = TextEditingController(
      text: _formatEditableNumber(widget.primaryBiomarker.valueNumeric),
    );
    _diastolicController = TextEditingController(
      text: _formatEditableNumber(widget.secondaryBiomarker?.valueNumeric),
    );
    _rangeLowController = TextEditingController(
      text: _formatEditableNumber(widget.primaryBiomarker.referenceRangeLow),
    );
    _rangeHighController = TextEditingController(
      text: _formatEditableNumber(widget.primaryBiomarker.referenceRangeHigh),
    );
    _unit = (widget.primaryBiomarker.rawUnit ?? (_isDualBP ? 'mmHg' : ''))
        .trim();
    _isAbnormal =
        (widget.primaryBiomarker.isAbnormal ?? false) ||
        (widget.secondaryBiomarker?.isAbnormal ?? false);

    _valueController.addListener(_onChanged);
    _diastolicController.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _valueController.removeListener(_onChanged);
    _diastolicController.removeListener(_onChanged);
    _valueController.dispose();
    _diastolicController.dispose();
    _rangeLowController.dispose();
    _rangeHighController.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    if (_isSaving) return false;
    final val = double.tryParse(_valueController.text.trim());
    if (val == null) return false;
    if (_isDualBP) {
      final dia = double.tryParse(_diastolicController.text.trim());
      return dia != null && val > 0 && dia > 0;
    }
    return true;
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    HapticFeedback.mediumImpact();

    setState(() => _isSaving = true);
    final repo = ref.read(medicalVaultRepositoryProvider);

    try {
      if (_isDualBP) {
        final sysVal = double.tryParse(_valueController.text.trim());
        final diaVal = double.tryParse(_diastolicController.text.trim());

        if (sysVal != null && diaVal != null) {
          await repo.updateBiomarker(widget.primaryBiomarker.id!, {
            'valueNumeric': sysVal,
            'isAbnormal': _isAbnormal,
          });
          await repo.updateBiomarker(widget.secondaryBiomarker!.id!, {
            'valueNumeric': diaVal,
            'isAbnormal': _isAbnormal,
          });
        }
      } else {
        final numVal = double.tryParse(_valueController.text.trim());
        if (numVal != null) {
          final lowText = _rangeLowController.text.trim();
          final highText = _rangeHighController.text.trim();
          final double? parsedLow =
              lowText.isEmpty ? null : double.tryParse(lowText);
          final double? parsedHigh =
              highText.isEmpty ? null : double.tryParse(highText);
          await repo.updateBiomarker(widget.primaryBiomarker.id!, {
            'valueNumeric': numVal,
            'isAbnormal': _isAbnormal,
            'referenceRangeLow': parsedLow,
            'referenceRangeHigh': parsedHigh,
          });
        }
      }

      ref.invalidate(medicalRecordsProvider);
      ref.invalidate(biomarkerTrendsProvider);

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update: $e')),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildRoundedField({
    required TextEditingController controller,
    required String hint,
    String? label,
    String? suffixText,
    bool autofocus = false,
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
          autofocus: autofocus,
          textAlign: textAlign,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style:
              textStyle ??
              theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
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
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );
    final active = _canSubmit && !_isSaving;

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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit Reading',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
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

              // Value Input(s)
              if (_isDualBP)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: _buildRoundedField(
                        controller: _valueController,
                        label: 'Systolic',
                        hint: '120',
                        autofocus: true,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                      child: Text(
                        '/',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _buildRoundedField(
                        controller: _diastolicController,
                        label: 'Diastolic',
                        hint: '80',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_unit.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 2, 16),
                        child: Text(
                          _unit,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                )
              else ...[
                _buildRoundedField(
                  controller: _valueController,
                  label: 'Value',
                  hint: 'Enter value',
                  suffixText: _unit.isEmpty ? null : _unit,
                  autofocus: true,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _buildRoundedField(
                        controller: _rangeLowController,
                        label: 'Min Normal (Optional)',
                        hint: 'e.g. 12.0',
                        textStyle: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildRoundedField(
                        controller: _rangeHighController,
                        label: 'Max Normal (Optional)',
                        hint: 'e.g. 16.0',
                        textStyle: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 14),

              // Subtle Out-of-Range Switch (refined coral-red)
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

              // Warm-Gold Gradient Save Button
              Material(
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
                    onTap: active ? _submit : null,
                    borderRadius: BorderRadius.circular(100),
                    child: Center(
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: AppLoader.small(),
                            )
                          : Text(
                              'Save Changes',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.onSurface.withValues(
                                        alpha: 0.38,
                                      ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
