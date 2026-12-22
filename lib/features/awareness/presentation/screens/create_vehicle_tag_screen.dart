import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/network/api_client.dart';
import '../widgets/ice_contact_editor.dart';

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
  bool _showIce = true;
  String _iceBloodGroup = '';
  List<dynamic> _mineTags = [];
  String? _error;

  static const _familyPresets = [
    'My Car',
    'My Bike',
    "Dad's Car",
    "Mom / Wife's Scooter",
    'Family Vehicle',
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
      final rawTags = results[1].data?['tags'];
      if (!mounted) return;
      setState(() {
        _hasPrivacyShield = isActive;
        _privacyMode = isActive;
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

  Future<void> _submit() async {
    final vehicleNumber = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    if (!_vehicleNumberRe.hasMatch(vehicleNumber)) {
      setState(() {
        _error = 'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    final phoneDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length < 10) {
      setState(() {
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

    return Scaffold(
      appBar: AppBar(title: const Text('New Vehicle Tag')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: primary.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  Icon(Icons.public_rounded, size: 16, color: primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Currently available in India only (+91 numbers & Indian vehicle plates).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'STEP ${_step + 1} OF 3',
              style: theme.textTheme.labelSmall?.copyWith(
                color: primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: List.generate(3, (i) {
                return Expanded(
                  child: Container(
                    height: 5,
                    margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: i <= _step ? primary : theme.dividerColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 24),
            if (_step == 0) ...[
              Text(
                'Which vehicle is this tag for?',
                style: GoogleFonts.outfit(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Enter your Indian registration number and an optional nickname.',
                style: GoogleFonts.lora(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              _styledField(
                theme: theme,
                controller: _vehicleNumberCtrl,
                label: 'VEHICLE NUMBER *',
                hint: 'e.g. KA01AB1234 or 22BH1234AA',
                caps: TextCapitalization.characters,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: 16),
              Text(
                'QUICK LABEL FOR FAMILY VEHICLES',
                style: GoogleFonts.outfit(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _familyPresets.map((preset) {
                  final selected = _labelCtrl.text.trim() == preset;
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => _labelCtrl.text = preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: selected
                            ? primary
                            : primary.withValues(alpha: 0.12),
                        border: Border.all(
                          color: selected
                              ? primary
                              : primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        preset,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? theme.colorScheme.onPrimary
                              : primary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              _styledField(
                theme: theme,
                controller: _labelCtrl,
                label: 'NICKNAME / VEHICLE NAME (OPTIONAL)',
                hint: "e.g. White Swift or Dad's Brezza",
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              _styledField(
                theme: theme,
                controller: _claimCtrl,
                label: 'PREPRINTED STICKER CODE (OPTIONAL)',
                hint: 'e.g. HM8492A',
                caps: TextCapitalization.characters,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: () {
                    final normalized =
                        _normalizeVehicleNumber(_vehicleNumberCtrl.text);
                    if (!_vehicleNumberRe.hasMatch(normalized)) {
                      setState(() {
                        _error =
                            'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
                      });
                      return;
                    }
                    setState(() {
                      _error = null;
                      _step = 1;
                    });
                  },
                  child: Text(
                    'Next',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ] else if (_step == 1) ...[
              Text(
                'Where should we send alerts?',
                style: GoogleFonts.outfit(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "Enter the driver's WhatsApp / phone number — can be your parent's, spouse's, or your own.",
                style: GoogleFonts.lora(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              _styledField(
                theme: theme,
                controller: _phoneCtrl,
                label: 'WHATSAPP / PHONE NUMBER *',
                hint: 'e.g. +91 98765 43210',
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: theme.dividerColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    onPressed: () => setState(() => _step = 0),
                    child: Text(
                      'Back',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    onPressed: () {
                      final digits =
                          _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                      if (digits.length < 10) {
                        setState(() {
                          _error =
                              'Enter a valid 10-digit WhatsApp / phone number.';
                        });
                        return;
                      }
                      setState(() {
                        _error = null;
                        _step = 2;
                      });
                    },
                    child: Text(
                      'Next',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Choose Privacy Mode',
                style: GoogleFonts.outfit(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: theme.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(color: theme.dividerColor),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Privacy Shield',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      _hasPrivacyShield
                          ? 'Hide driver number; receive private alerts & masked calls'
                          : 'Direct Mode active (driver number visible on scan)',
                      style: GoogleFonts.lora(fontSize: 12.5),
                    ),
                    value: _hasPrivacyShield && _privacyMode,
                    onChanged: _hasPrivacyShield
                        ? (v) => setState(() => _privacyMode = v)
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              IceContactEditor(
                showIce: _showIce,
                onToggleShowIce: (v) => setState(() => _showIce = v),
                nameController: _iceNameCtrl,
                phoneController: _icePhoneCtrl,
                bloodGroup: _iceBloodGroup,
                onBloodGroupChanged: (bg) =>
                    setState(() => _iceBloodGroup = bg),
                driverPhone: _phoneCtrl.text,
                suggestions: collectIceSuggestions(
                  _mineTags,
                  currentDriverPhone: _phoneCtrl.text,
                ),
                onChanged: () => setState(() {
                  if (_error != null) _error = null;
                }),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: theme.dividerColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    onPressed: () => setState(() => _step = 1),
                    child: Text(
                      'Back',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: Text(
                      _submitting ? 'Saving...' : 'Generate Tag',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _styledField({
    required ThemeData theme,
    required TextEditingController controller,
    required String label,
    required String hint,
    TextCapitalization caps = TextCapitalization.none,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            textCapitalization: caps,
            keyboardType: keyboardType,
            onChanged: onChanged,
            style: GoogleFonts.outfit(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                fontSize: 13.5,
              ),
              isDense: true,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}
