import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/network/api_client.dart';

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
  Map<String, String>? _savedIce;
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
  final _iceBloodCtrl = TextEditingController();
  final _iceNameCtrl = TextEditingController();
  final _icePhoneCtrl = TextEditingController();

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  bool _arePhonesSame(String a, String b) {
    final da = a.replaceAll(RegExp(r'\D'), '');
    final db = b.replaceAll(RegExp(r'\D'), '');
    if (da.isEmpty || db.isEmpty) return false;
    final ta = da.length >= 10 ? da.substring(da.length - 10) : da;
    final tb = db.length >= 10 ? db.substring(db.length - 10) : db;
    return ta == tb;
  }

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
      Map<String, String>? foundIce;
      final rawTags = results[1].data?['tags'];
      if (rawTags is List) {
        for (final item in rawTags) {
          if (item is Map) {
            final phone = (item['iceContactPhone'] ?? '').toString().trim();
            if (phone.isNotEmpty) {
              foundIce = {
                'bloodGroup': (item['iceBloodGroup'] ?? '').toString().trim(),
                'contactName': (item['iceContactName'] ?? '').toString().trim(),
                'contactPhone': phone,
              };
              break;
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _hasPrivacyShield = isActive;
        _privacyMode = isActive;
        _savedIce = foundIce;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _vehicleNumberCtrl.dispose();
    _labelCtrl.dispose();
    _phoneCtrl.dispose();
    _claimCtrl.dispose();
    _iceBloodCtrl.dispose();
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
    if (_showIce && _arePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)) {
      setState(() {
        _error =
            'Emergency (ICE) contact number cannot be the same as your vehicle contact number. Please use a family member or friend\'s number.';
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
        if (_iceBloodCtrl.text.trim().isNotEmpty)
          'iceBloodGroup': _iceBloodCtrl.text.trim(),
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
              // Visible Emergency (ICE) Contact Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: theme.colorScheme.error.withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.medical_services_outlined,
                          size: 18,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Emergency (ICE) Contact',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                        Switch.adaptive(
                          value: _showIce,
                          activeTrackColor: theme.colorScheme.error,
                          onChanged: (v) => setState(() => _showIce = v),
                        ),
                      ],
                    ),
                    Text(
                      'Add a family member or friend\'s number — do not enter your own vehicle contact number.',
                      style: GoogleFonts.lora(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (_savedIce != null) ...[
                      const SizedBox(height: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _showIce = true;
                            _iceBloodCtrl.text = _savedIce!['bloodGroup'] ?? '';
                            _iceNameCtrl.text = _savedIce!['contactName'] ?? '';
                            _icePhoneCtrl.text =
                                _savedIce!['contactPhone'] ?? '';
                            _error = null;
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Use saved ICE: ${(_savedIce!['contactName'] ?? '').isNotEmpty ? _savedIce!['contactName'] : 'Emergency'} • ${_savedIce!['contactPhone']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Apply',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_showIce) ...[
                      const SizedBox(height: 12),
                      _styledField(
                        theme: theme,
                        controller: _iceNameCtrl,
                        label: 'EMERGENCY CONTACT NAME',
                        hint: 'e.g. Dad / Spouse',
                      ),
                      const SizedBox(height: 10),
                      _styledField(
                        theme: theme,
                        controller: _icePhoneCtrl,
                        label: 'EMERGENCY PHONE (DIFFERENT FROM YOURS)',
                        hint: '10-digit family member mobile',
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => setState(() {
                          if (_error != null) _error = null;
                        }),
                      ),
                      const SizedBox(height: 10),
                      _styledField(
                        theme: theme,
                        controller: _iceBloodCtrl,
                        label: 'BLOOD GROUP (OPTIONAL)',
                        hint: 'e.g. O+, B+, AB-',
                        caps: TextCapitalization.characters,
                      ),
                      if (_arePhonesSame(
                        _phoneCtrl.text,
                        _icePhoneCtrl.text,
                      )) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Emergency (ICE) number cannot be the same as your vehicle contact number.',
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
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
