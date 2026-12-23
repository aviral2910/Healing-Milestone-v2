import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/network/api_client.dart';
import '../widgets/ice_contact_editor.dart';
import '../widgets/safe_caller_contact_card.dart';

class CreateVehicleTagScreen extends ConsumerStatefulWidget {
  const CreateVehicleTagScreen({super.key});

  @override
  ConsumerState<CreateVehicleTagScreen> createState() =>
      _CreateVehicleTagScreenState();
}

class _CreateVehicleTagScreenState
    extends ConsumerState<CreateVehicleTagScreen> {
  int _step = 0;
  bool _submitting = false;
  bool _privacyMode = false;
  bool _hasPrivacyShield = false;
  String _maskedCallerNumber = '';
  String _callerVcardUrl = kDefaultCallerVcardUrl;
  bool _showIce = true;
  bool _showClaimField = false;
  String _iceBloodGroup = '';
  List<dynamic> _mineTags = [];
  String? _error;

  static const _familyPresets = [
    'My Car',
    'My Bike',
    "Dad's Car",
    "Mom's Scooter",
    'Family',
  ];

  final _vehicleNumberCtrl = TextEditingController();
  final _labelCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _claimCtrl = TextEditingController();
  final _iceNameCtrl = TextEditingController();
  final _icePhoneCtrl = TextEditingController();

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  bool get _isPlateValid =>
      _vehicleNumberRe.hasMatch(_normalizeVehicleNumber(_vehicleNumberCtrl.text));

  bool get _isPhoneValid =>
      _phoneCtrl.text.replaceAll(RegExp(r'\D'), '').length >= 10;

  @override
  void initState() {
    super.initState();
    _loadPrivacyStatus();
  }

  Future<void> _loadPrivacyStatus() async {
    try {
      final dio = ref.read(apiClientProvider).dio;
      final results = await Future.wait([
        dio.get('/api/tags-qr/privacy-plan'),
        dio.get('/api/tags-qr/mine'),
      ]);
      final isActive = (results[0].data?['isActive'] as bool?) ?? false;
      final callerNum =
          (results[0].data?['maskedCallerNumber'] as String?)?.trim() ?? '';
      final vcardUrl =
          (results[0].data?['callerVcardUrl'] as String?)?.trim() ?? '';
      final rawTags = results[1].data?['tags'];
      if (!mounted) return;
      setState(() {
        _hasPrivacyShield = isActive;
        _privacyMode = isActive;
        _maskedCallerNumber = callerNum;
        if (vcardUrl.isNotEmpty) {
          _callerVcardUrl = vcardUrl;
        }
        _mineTags = rawTags is List ? rawTags : [];
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _vehicleNumberCtrl.dispose();
    _labelCtrl.dispose();
    _phoneCtrl.dispose();
    _claimCtrl.dispose();
    _iceNameCtrl.dispose();
    _icePhoneCtrl.dispose();
    super.dispose();
  }

  void _advanceToStepTwo() {
    if (!_isPlateValid) {
      setState(() {
        _error = 'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    if (!_isPhoneValid) {
      setState(() {
        _error = 'Enter a valid 10-digit WhatsApp / phone number.';
      });
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  Future<void> _submit() async {
    final vehicleNumber = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    if (!_vehicleNumberRe.hasMatch(vehicleNumber)) {
      setState(() {
        _step = 0;
        _error = 'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    final phoneDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length < 10) {
      setState(() {
        _step = 0;
        _error = 'Enter a valid 10-digit WhatsApp / phone number.';
      });
      return;
    }
    if (_showIce && areIcePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)) {
      setState(() {
        _error =
            'Emergency (ICE) contact number cannot be the same as this vehicle driver\'s contact number.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final code = _claimCtrl.text.trim().toUpperCase();
      final payload = {
        'vehicleNumber': vehicleNumber,
        if (_labelCtrl.text.trim().isNotEmpty)
          'vehicleLabel': _labelCtrl.text.trim(),
        'whatsappNumber': _phoneCtrl.text.trim(),
        'showPhone': !(_hasPrivacyShield && _privacyMode),
        'showIce': _showIce,
        if (_iceBloodGroup.trim().isNotEmpty)
          'iceBloodGroup': _iceBloodGroup.trim(),
        if (_iceNameCtrl.text.trim().isNotEmpty)
          'iceContactName': _iceNameCtrl.text.trim(),
        if (_icePhoneCtrl.text.trim().isNotEmpty)
          'iceContactPhone': _icePhoneCtrl.text.trim(),
      };
      if (code.isNotEmpty) {
        await ref
            .read(apiClientProvider)
            .dio
            .post('/api/tags-qr/$code/claim', data: payload);
      } else {
        await ref
            .read(apiClientProvider)
            .dio
            .post('/api/tags-qr/create', data: payload);
      }
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      setState(() {
        _submitting = false;
        _error = detail ??
            'Could not save vehicle tag. Please check details or Vehicle Slot limit.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error =
            'Could not save vehicle tag. Please check details or Vehicle Slot limit.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final errColor = theme.colorScheme.error;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) {
          setState(() {
            _error = null;
            _step = 0;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'New Vehicle Tag',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.30),
                    ),
                  ),
                  child: Text(
                    '${_step + 1} / 2',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: _step == 0
                ? SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      onPressed: _advanceToStepTwo,
                      child: Text(
                        'Continue',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurface,
                          side: BorderSide(color: theme.dividerColor),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        onPressed: _submitting
                            ? null
                            : () => setState(() {
                                  _error = null;
                                  _step = 0;
                                }),
                        child: Text(
                          'Back',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                          onPressed: _submitting ? null : _submit,
                          child: _submitting
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Saving...',
                                      style: GoogleFonts.outfit(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ],
                                )
                              : Text(
                                  'Generate Tag',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        body: Column(
          children: [
            // Thin 2-segment animated progress bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Row(
                children: List.generate(2, (i) {
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: 3,
                      margin: EdgeInsets.only(right: i == 0 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: i <= _step
                            ? primary
                            : theme.dividerColor.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                children: _step == 0
                    ? _buildStepOne(theme, primary, errColor)
                    : _buildStepTwo(theme, primary, errColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildStepOne(
    ThemeData theme,
    Color primary,
    Color errColor,
  ) {
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'Vehicle & Driver',
              style: GoogleFonts.outfit(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Text(
              'India · +91',
              style: GoogleFonts.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'Plate number and driver phone for scan alerts.',
        style: GoogleFonts.outfit(
          fontSize: 13.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 14),
        _errorBanner(errColor, _error!),
      ],
      const SizedBox(height: 18),
      // Grouped required inputs card
      Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Column(
          children: [
            _groupedInput(
              theme: theme,
              primary: primary,
              controller: _vehicleNumberCtrl,
              label: 'VEHICLE NUMBER *',
              hint: 'KA01AB1234 or 22BH1234AA',
              caps: TextCapitalization.characters,
              isValid: _isPlateValid,
              leading: Icon(
                Icons.directions_car_outlined,
                size: 19,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onChanged: (_) => setState(() {
                if (_error != null) _error = null;
              }),
            ),
            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.6),
            ),
            _groupedInput(
              theme: theme,
              primary: primary,
              controller: _phoneCtrl,
              label: 'DRIVER WHATSAPP / PHONE *',
              hint: '98765 43210',
              keyboardType: TextInputType.phone,
              isValid: _isPhoneValid,
              leading: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '+91',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              onChanged: (_) => setState(() {
                if (_error != null) _error = null;
              }),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      Text(
        'NICKNAME (OPTIONAL)',
        style: GoogleFonts.outfit(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
          color: primary.withValues(alpha: 0.9),
        ),
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _familyPresets.map((preset) {
            final selected = _labelCtrl.text.trim() == preset;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() {
                  _labelCtrl.text = selected ? '' : preset;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: selected
                        ? primary
                        : primary.withValues(alpha: 0.11),
                    border: Border.all(
                      color: selected
                          ? primary
                          : primary.withValues(alpha: 0.38),
                    ),
                  ),
                  child: Text(
                    preset,
                    style: GoogleFonts.outfit(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? theme.colorScheme.onPrimary
                          : primary,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.dividerColor),
        ),
        child: TextField(
          controller: _labelCtrl,
          onChanged: (_) => setState(() {}),
          style: GoogleFonts.outfit(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            hintText: "e.g. White Swift or Dad's Brezza",
            hintStyle: GoogleFonts.outfit(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.34),
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
            isDense: true,
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
      const SizedBox(height: 18),
      // Collapsible optional preprinted sticker code
      Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.dividerColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: () => setState(() => _showClaimField = !_showClaimField),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 19,
                      color: _claimCtrl.text.trim().isNotEmpty
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _claimCtrl.text.trim().isNotEmpty
                            ? 'Sticker code: ${_claimCtrl.text.trim().toUpperCase()}'
                            : 'Have a preprinted sticker code?',
                        style: GoogleFonts.outfit(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _claimCtrl.text.trim().isNotEmpty
                              ? primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _showClaimField ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _showClaimField
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: Column(
                        children: [
                          Divider(
                            height: 1,
                            color: theme.dividerColor.withValues(alpha: 0.55),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _claimCtrl,
                            textCapitalization: TextCapitalization.characters,
                            onChanged: (_) => setState(() {}),
                            style: GoogleFonts.outfit(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                            decoration: InputDecoration(
                              hintText: 'e.g. HM8492A',
                              hintStyle: GoogleFonts.outfit(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.34),
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                letterSpacing: 0,
                              ),
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildStepTwo(
    ThemeData theme,
    Color primary,
    Color errColor,
  ) {
    final normalizedPlate = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    final label = _labelCtrl.text.trim();
    final shieldActive = _hasPrivacyShield && _privacyMode;

    return [
      Text(
        'Privacy & Emergency',
        style: GoogleFonts.outfit(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        'Control caller privacy and add an optional emergency contact.',
        style: GoogleFonts.outfit(
          fontSize: 13.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 14),
      // Compact summary strip for Step 1 values
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.7)),
        ),
        child: Row(
          children: [
            Icon(Icons.directions_car_outlined, size: 17, color: primary),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label.isNotEmpty ? '$normalizedPlate · $label' : normalizedPlate,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                foregroundColor: primary,
              ),
              onPressed: () => setState(() {
                _error = null;
                _step = 0;
              }),
              child: Text(
                'Edit',
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        _errorBanner(errColor, _error!),
      ],
      const SizedBox(height: 16),
      // Privacy Shield card
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: shieldActive
                ? primary.withValues(alpha: 0.45)
                : theme.dividerColor,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (shieldActive ? primary : theme.colorScheme.onSurface)
                    .withValues(alpha: shieldActive ? 0.14 : 0.06),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                Icons.shield_outlined,
                size: 19,
                color: shieldActive
                    ? primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Privacy Shield',
                    style: GoogleFonts.outfit(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _hasPrivacyShield
                        ? 'Hide driver number; use private alerts & masked calls'
                        : 'Direct Mode — driver number visible on scan',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: shieldActive,
              activeTrackColor: primary,
              onChanged: _hasPrivacyShield
                  ? (v) => setState(() => _privacyMode = v)
                  : null,
            ),
          ],
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: shieldActive && _maskedCallerNumber.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SafeCallerContactCard(
                  callerNumber: _maskedCallerNumber,
                  vcardUrl: _callerVcardUrl,
                ),
              )
            : const SizedBox.shrink(),
      ),
      const SizedBox(height: 14),
      IceContactEditor(
        showIce: _showIce,
        onToggleShowIce: (v) => setState(() => _showIce = v),
        nameController: _iceNameCtrl,
        phoneController: _icePhoneCtrl,
        bloodGroup: _iceBloodGroup,
        onBloodGroupChanged: (bg) => setState(() => _iceBloodGroup = bg),
        driverPhone: _phoneCtrl.text,
        suggestions: collectIceSuggestions(
          _mineTags,
          currentDriverPhone: _phoneCtrl.text,
        ),
        onChanged: () => setState(() {
          if (_error != null) _error = null;
        }),
      ),
    ];
  }

  Widget _groupedInput({
    required ThemeData theme,
    required Color primary,
    required TextEditingController controller,
    required String label,
    required String hint,
    required Widget leading,
    required bool isValid,
    TextCapitalization caps = TextCapitalization.none,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  textCapitalization: caps,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  style: GoogleFonts.outfit(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: GoogleFonts.outfit(
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: 0.34),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w400,
                    ),
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (isValid) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle_rounded, size: 18, color: primary),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(Color errColor, String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: errColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: errColor.withValues(alpha: 0.32)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 17, color: errColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: errColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
