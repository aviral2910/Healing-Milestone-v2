import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/ice_contact_editor.dart';
import '../widgets/safe_caller_contact_card.dart';

class CreateVehicleTagScreen extends ConsumerStatefulWidget {
  const CreateVehicleTagScreen({super.key});

  @override
  ConsumerState<CreateVehicleTagScreen> createState() =>
      _CreateVehicleTagScreenState();
}

class _CreateVehicleTagScreenState extends ConsumerState<CreateVehicleTagScreen>
    with WidgetsBindingObserver {
  int _step = 0; // 0: Vehicle, 1: Phone, 2: ICE, 3: Privacy
  bool _submitting = false;
  bool _refreshingPlan = false;
  bool _privacyMode = false;
  bool _hasPrivacyShield = false;
  String _maskedCallerNumber = '';
  String _callerVcardUrl = kDefaultCallerVcardUrl;
  bool _showIce = true;
  bool _showClaimField = false;
  List<dynamic> _mineTags = [];
  String? _error;

  _CreatedTagSummary? _createdTag;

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

  String _formatIndianPlate(String raw) {
    final clean = _normalizeVehicleNumber(raw);
    final std =
        RegExp(r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{4})$').firstMatch(clean);
    if (std != null) {
      return [std.group(1), std.group(2), std.group(3), std.group(4)]
          .where((p) => p != null && p.isNotEmpty)
          .join(' ');
    }
    final bh = RegExp(r'^(\d{2})(BH)(\d{4})([A-Z]{1,2})$').firstMatch(clean);
    if (bh != null) {
      return '${bh.group(1)} ${bh.group(2)} ${bh.group(3)} ${bh.group(4)}';
    }
    return clean;
  }

  bool get _isPlateValid =>
      _vehicleNumberRe.hasMatch(_normalizeVehicleNumber(_vehicleNumberCtrl.text));

  bool get _isPhoneValid =>
      _phoneCtrl.text.replaceAll(RegExp(r'\D'), '').length >= 10;

  bool get _isIceValid => isIceConfigValid(
        showIce: _showIce,
        name: _iceNameCtrl.text,
        phone: _icePhoneCtrl.text,
        driverPhone: _phoneCtrl.text,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPrivacyStatus();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _createdTag == null) {
      _loadPrivacyStatus(silent: true);
    }
  }

  Future<void> _loadPrivacyStatus({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _refreshingPlan = true);
    }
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
      final wasActive = _hasPrivacyShield;
      setState(() {
        _hasPrivacyShield = isActive;
        if (isActive && !wasActive) {
          _privacyMode = true;
        } else if (!isActive) {
          _privacyMode = false;
        }
        _maskedCallerNumber = callerNum;
        if (vcardUrl.isNotEmpty) {
          _callerVcardUrl = vcardUrl;
        }
        _mineTags = rawTags is List ? rawTags : [];
        _refreshingPlan = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _refreshingPlan = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vehicleNumberCtrl.dispose();
    _labelCtrl.dispose();
    _phoneCtrl.dispose();
    _claimCtrl.dispose();
    _iceNameCtrl.dispose();
    _icePhoneCtrl.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_step == 0) {
      if (!_isPlateValid) {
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
      return;
    }
    if (_step == 1) {
      if (!_isPhoneValid) {
        setState(() {
          _error = 'Enter a valid 10-digit WhatsApp / phone number.';
        });
        return;
      }
      setState(() {
        _error = null;
        _step = 2;
      });
      return;
    }
    if (_step == 2) {
      if (!_isIceValid) {
        setState(() {
          _error = areIcePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)
              ? "Emergency (ICE) contact number cannot match the vehicle driver's number."
              : 'Enter both emergency contact name and a valid 10-digit phone number (or turn off the toggle to skip).';
        });
        return;
      }
      setState(() {
        _error = null;
        _step = 3;
      });
    }
  }

  Future<void> _submit() async {
    final vehicleNumber = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    if (!_vehicleNumberRe.hasMatch(vehicleNumber)) {
      setState(() {
        _step = 0;
        _error =
            'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    if (!_isPhoneValid) {
      setState(() {
        _step = 1;
        _error = 'Enter a valid 10-digit WhatsApp / phone number.';
      });
      return;
    }
    if (!_isIceValid) {
      setState(() {
        _step = 2;
        _error = areIcePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)
            ? "Emergency (ICE) contact number cannot match the vehicle driver's number."
            : 'Enter both emergency contact name and a valid 10-digit phone number (or turn off the toggle to skip).';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final code = _claimCtrl.text.trim().toUpperCase();
      final usePrivacy = _hasPrivacyShield && _privacyMode;
      final payload = {
        'vehicleNumber': vehicleNumber,
        if (_labelCtrl.text.trim().isNotEmpty)
          'vehicleLabel': _labelCtrl.text.trim(),
        'whatsappNumber': _phoneCtrl.text.trim(),
        'showPhone': !usePrivacy,
        'showIce': _showIce,
        if (_showIce && _iceNameCtrl.text.trim().isNotEmpty)
          'iceContactName': _iceNameCtrl.text.trim(),
        if (_showIce && _icePhoneCtrl.text.trim().isNotEmpty)
          'iceContactPhone': _icePhoneCtrl.text.trim(),
      };

      final dio = ref.read(apiClientProvider).dio;
      final Response<dynamic> res = code.isNotEmpty
          ? await dio.post('/api/tags-qr/$code/claim', data: payload)
          : await dio.post('/api/tags-qr/create', data: payload);

      if (!mounted) return;
      final tagObj = res.data is Map ? res.data['tag'] : null;
      final createdCode = tagObj is Map && tagObj['tagCode'] != null
          ? tagObj['tagCode'].toString()
          : (code.isNotEmpty ? code : '');

      if (createdCode.isNotEmpty) {
        setState(() {
          _submitting = false;
          _createdTag = _CreatedTagSummary(
            tagCode: createdCode,
            vehicleNumber: vehicleNumber,
            vehicleLabel: _labelCtrl.text.trim().isNotEmpty
                ? _labelCtrl.text.trim()
                : _formatIndianPlate(vehicleNumber),
            isPrivacyOn: usePrivacy,
            isClaimedPhysical: code.isNotEmpty,
          );
        });
        return;
      }

      Navigator.pop(context, true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      setState(() {
        _submitting = false;
        _error = detail ??
            'Could not save vehicle tag. Please check details or vehicle limit.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error =
            'Could not save vehicle tag. Please check details or vehicle limit.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final errColor = theme.colorScheme.error;
    final isDark = theme.brightness == Brightness.dark;

    if (_createdTag != null) {
      return _buildQrReadyScaffold(theme, primary, isDark, _createdTag!);
    }

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) {
          setState(() {
            _error = null;
            _step -= 1;
          });
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Quiet Web-Style Back Pill
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: theme.dividerColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_back_rounded,
                              size: 15,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'Back to My Vehicle Tags',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Single Clean Web-Style Wizard Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF141417)
                            : theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'STEP ${_step + 1} OF 4',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                              color: primary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          // 4-segment pill progress bar
                          Row(
                            children: List.generate(4, (i) {
                              return Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  height: 5,
                                  margin: EdgeInsets.only(right: i < 3 ? 7 : 0),
                                  decoration: BoxDecoration(
                                    color: i <= _step
                                        ? primary
                                        : theme.colorScheme.onSurface
                                            .withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              );
                            }),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            _errorBanner(errColor, _error!),
                          ],
                          const SizedBox(height: 22),
                          if (_step == 0)
                            ..._buildStepVehicle(theme, primary, isDark)
                          else if (_step == 1)
                            ..._buildStepPhone(theme, primary, isDark)
                          else if (_step == 2)
                            ..._buildStepIce(theme, primary)
                          else
                            ..._buildStepPrivacy(theme, primary, isDark),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStepVehicle(ThemeData theme, Color primary, bool isDark) {
    final hasInput = _vehicleNumberCtrl.text.trim().isNotEmpty;
    return [
      Text(
        'Enter Vehicle Details',
        style: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      const SizedBox(height: 5),
      Text(
        'Vehicle registration number is required. You can also add an optional nickname (shown on scan).',
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          height: 1.45,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 18),
      _webInput(
        theme: theme,
        primary: primary,
        isDark: isDark,
        controller: _vehicleNumberCtrl,
        label: 'Vehicle Number *',
        hint: 'e.g. KA01AB1234 or 22BH1234AA',
        caps: TextCapitalization.characters,
        mono: true,
        autofocus: true,
        onChanged: (_) => setState(() {
          if (_error != null) _error = null;
        }),
      ),
      if (hasInput && !_isPlateValid) ...[
        const SizedBox(height: 5),
        Text(
          'Enter a valid plate format (e.g. KA01AB1234 or 22BH1234AA).',
          style: GoogleFonts.outfit(
            fontSize: 11.5,
            color: const Color(0xFFFBBF24),
          ),
        ),
      ],
      const SizedBox(height: 16),
      Text(
        'Who drives this? (Quick label for family vehicles)',
        style: GoogleFonts.outfit(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.82),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 7,
        runSpacing: 7,
        children: _familyPresets.map((preset) {
          final selected = _labelCtrl.text.trim() == preset;
          return InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() {
              _labelCtrl.text = selected ? '' : preset;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: selected ? AppTheme.primaryGradient(context) : null,
                color: selected ? null : primary.withValues(alpha: 0.11),
                border: Border.all(
                  color: selected
                      ? const Color(0xFFF3D878)
                      : primary.withValues(alpha: 0.30),
                ),
              ),
              child: Text(
                preset,
                style: GoogleFonts.outfit(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? theme.colorScheme.onPrimary : primary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
      const SizedBox(height: 16),
      _webInput(
        theme: theme,
        primary: primary,
        isDark: isDark,
        controller: _labelCtrl,
        label: 'Vehicle Nickname (Optional)',
        hint: "e.g. White Swift or Dad's Brezza",
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      // Subtle collapsible preprinted sticker code
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _showClaimField = !_showClaimField),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(
                Icons.qr_code_2_rounded,
                size: 16,
                color: _claimCtrl.text.trim().isNotEmpty
                    ? primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _claimCtrl.text.trim().isNotEmpty
                      ? 'Preprinted sticker: ${_claimCtrl.text.trim().toUpperCase()}'
                      : 'Have a preprinted sticker code?',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _claimCtrl.text.trim().isNotEmpty
                        ? primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                _showClaimField
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
      if (_showClaimField) ...[
        const SizedBox(height: 8),
        _webInput(
          theme: theme,
          primary: primary,
          isDark: isDark,
          controller: _claimCtrl,
          label: 'Preprinted Sticker Code (Optional)',
          hint: 'e.g. HM8492A',
          caps: TextCapitalization.characters,
          mono: true,
          onChanged: (_) => setState(() {}),
        ),
      ],
      const SizedBox(height: 22),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          _nextPillButton(
            primary: primary,
            onPrimary: theme.colorScheme.onPrimary,
            label: 'Next',
            enabled: _isPlateValid,
            onPressed: _nextStep,
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildStepPhone(ThemeData theme, Color primary, bool isDark) {
    final hasInput = _phoneCtrl.text.trim().isNotEmpty;
    return [
      Text(
        'Where should we send alerts?',
        style: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      const SizedBox(height: 5),
      Text(
        "Enter the driver's WhatsApp / phone number — can be your parent's, spouse's, or your own (kept hidden with Privacy Shield).",
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          height: 1.45,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 18),
      _webInput(
        theme: theme,
        primary: primary,
        isDark: isDark,
        controller: _phoneCtrl,
        label: 'WhatsApp / Phone Number *',
        hint: 'e.g. +91 98765 43210',
        keyboardType: TextInputType.phone,
        autofocus: true,
        onChanged: (_) => setState(() {
          if (_error != null) _error = null;
        }),
      ),
      if (hasInput && !_isPhoneValid) ...[
        const SizedBox(height: 6),
        Text(
          'Enter at least 10 digits for a valid phone number.',
          style: GoogleFonts.outfit(
            fontSize: 11.5,
            color: const Color(0xFFFBBF24),
          ),
        ),
      ],
      const SizedBox(height: 22),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _backPillButton(
            theme: theme,
            onPressed: () => setState(() {
              _error = null;
              _step = 0;
            }),
          ),
          _nextPillButton(
            primary: primary,
            onPrimary: theme.colorScheme.onPrimary,
            label: 'Next',
            enabled: _isPhoneValid,
            onPressed: _nextStep,
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildStepIce(ThemeData theme, Color primary) {
    return [
      Text(
        'Add Emergency (ICE) Contact',
        style: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      const SizedBox(height: 5),
      Text(
        'In an accident or urgent road emergency, passersby can reach a family member in 1 tap. Fill in the details below (or switch off to skip).',
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          height: 1.45,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),
      IceContactEditor(
        showIce: _showIce,
        onToggleShowIce: (v) => setState(() {
          _showIce = v;
          if (_error != null) _error = null;
        }),
        nameController: _iceNameCtrl,
        phoneController: _icePhoneCtrl,
        driverPhone: _phoneCtrl.text,
        suggestions: collectIceSuggestions(
          _mineTags,
          currentDriverPhone: _phoneCtrl.text,
        ),
        onChanged: () => setState(() {
          if (_error != null) _error = null;
        }),
      ),
      const SizedBox(height: 22),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _backPillButton(
            theme: theme,
            onPressed: () => setState(() {
              _error = null;
              _step = 1;
            }),
          ),
          _nextPillButton(
            primary: primary,
            onPrimary: theme.colorScheme.onPrimary,
            label: 'Next',
            enabled: _isIceValid,
            onPressed: _nextStep,
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildStepPrivacy(ThemeData theme, Color primary, bool isDark) {
    final shieldActive = _hasPrivacyShield && _privacyMode;
    return [
      Text(
        'Choose Your Privacy Mode',
        style: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      const SizedBox(height: 5),
      Text(
        'You can toggle Privacy Shield ON or OFF anytime from your dashboard.',
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          height: 1.45,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),

      // Single Web-Style Privacy Switch Box (Option A Store-Safe)
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF09090B)
              : theme.colorScheme.onSurface.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: shieldActive
                ? primary.withValues(alpha: 0.45)
                : theme.dividerColor,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Privacy Shield (Hide Phone Number)',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        shieldActive
                            ? 'ON — Your phone number stays 100% hidden. Scanners reach you via masked calls & private alerts.'
                            : 'OFF (Direct Mode) — Scanners see a direct Call & WhatsApp button with your real number.',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          height: 1.4,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  value: shieldActive,
                  activeTrackColor: primary,
                  onChanged: _hasPrivacyShield
                      ? (v) => setState(() => _privacyMode = v)
                      : null,
                ),
              ],
            ),
            if (!_hasPrivacyShield) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: primary.withValues(alpha: 0.30)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Want to hide your phone & WhatsApp number?',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          height: 1.45,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        children: [
                          const TextSpan(
                            text:
                                'Privacy Shield hides your number on all your QRs with masked calls & private alerts. Manage it on ',
                          ),
                          TextSpan(
                            text: 'healingmilestones.in/tag',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              color: primary,
                            ),
                          ),
                          const TextSpan(
                            text: ' (web) — syncs automatically here.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),
                    OutlinedButton.icon(
                      onPressed: _refreshingPlan
                          ? null
                          : () => _loadPrivacyStatus(silent: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        side: BorderSide(
                          color: primary.withValues(alpha: 0.45),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: _refreshingPlan
                          ? SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: primary,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 14),
                      label: Text(
                        _refreshingPlan ? 'Checking...' : 'Refresh Status',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      if (shieldActive && _maskedCallerNumber.isNotEmpty) ...[
        const SizedBox(height: 12),
        SafeCallerContactCard(
          callerNumber: _maskedCallerNumber,
          vcardUrl: _callerVcardUrl,
        ),
      ],
      const SizedBox(height: 22),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _backPillButton(
            theme: theme,
            onPressed: _submitting
                ? null
                : () => setState(() {
                      _error = null;
                      _step = 2;
                    }),
          ),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: theme.colorScheme.onPrimary,
              disabledBackgroundColor: primary.withValues(alpha: 0.4),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: _submitting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.onPrimary,
                    ),
                  )
                : Text(
                    _claimCtrl.text.trim().isNotEmpty
                        ? 'Activate Sticker'
                        : 'Generate Vehicle Tag',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ],
      ),
    ];
  }

  Widget _buildQrReadyScaffold(
    ThemeData theme,
    Color primary,
    bool isDark,
    _CreatedTagSummary created,
  ) {
    final tagUrl = 'https://healingmilestones.in/tag/${created.tagCode}';
    final formattedPlate = _formatIndianPlate(created.vehicleNumber);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, true);
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 36),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF141417)
                        : theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: primary.withValues(alpha: 0.30)),
                  ),
                  child: Column(
                    children: [
                      // Green LIVE Pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color:
                                const Color(0xFF10B981).withValues(alpha: 0.40),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 14,
                              color: Color(0xFF34D399),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              created.isClaimedPhysical
                                  ? 'STICKER IS LIVE'
                                  : 'VEHICLE QR IS LIVE',
                              style: GoogleFonts.outfit(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.9,
                                color: const Color(0xFF34D399),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${created.vehicleLabel} is Protected!',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$formattedPlate · Tag ${created.tagCode}',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 18),
                      // Live Scannable White QR Frame (exact Web look)
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.45),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            QrImageView(
                              data: tagUrl,
                              size: 156,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              created.tagCode,
                              style: GoogleFonts.outfit(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.6,
                                color: const Color(0xFF27272A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'WHAT WOULD YOU LIKE TO DO NEXT?',
                          style: GoogleFonts.outfit(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Action Card 1: Share / Print
                      _qrReadyActionTile(
                        theme: theme,
                        isDark: isDark,
                        iconBg: theme.colorScheme.onSurface
                            .withValues(alpha: 0.07),
                        icon: Icons.share_rounded,
                        iconColor: primary,
                        title: 'Share or Print Free Today',
                        subtitle:
                            'Share your tag link or print your free windshield card from healingmilestones.in/tag.',
                        onTap: () async {
                          await SharePlus.instance.share(
                            ShareParams(
                              text:
                                  'My Healing Milestones Vehicle Safety Tag ($formattedPlate): $tagUrl',
                              subject: 'Vehicle Safety QR · $formattedPlate',
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      // Action Card 2: Physical Vinyl Sticker info
                      _qrReadyActionTile(
                        theme: theme,
                        isDark: isDark,
                        iconBg: primary.withValues(alpha: 0.14),
                        icon: Icons.qr_code_scanner_rounded,
                        iconColor: primary,
                        title: 'Using a Physical Vinyl Sticker?',
                        subtitle:
                            'When you get a physical sticker, scan it from your dashboard to link or replace this digital QR in 1 tap (no extra slot used).',
                      ),
                      if (created.isPrivacyOn &&
                          _maskedCallerNumber.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SafeCallerContactCard(
                          callerNumber: _maskedCallerNumber,
                          vcardUrl: _callerVcardUrl,
                        ),
                      ] else if (!_hasPrivacyShield) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.shield_outlined,
                                  size: 18,
                                  color: primary,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Want to hide your phone number?',
                                      style: GoogleFonts.outfit(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Right now scanners see your real phone number. Manage Privacy Shield on healingmilestones.in/tag anytime — syncs automatically.',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11.2,
                                        height: 1.4,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Go to My Dashboard',
                                style: GoogleFonts.outfit(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward_rounded, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _qrReadyActionTile({
    required ThemeData theme,
    required bool isDark,
    required Color iconBg,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return Material(
      color: isDark
          ? const Color(0xFF09090B).withValues(alpha: 0.75)
          : theme.colorScheme.onSurface.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.outfit(
                        fontSize: 11.2,
                        height: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _webInput({
    required ThemeData theme,
    required Color primary,
    required bool isDark,
    required TextEditingController controller,
    required String label,
    required String hint,
    TextCapitalization caps = TextCapitalization.none,
    TextInputType keyboardType = TextInputType.text,
    bool mono = false,
    bool autofocus = false,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          autofocus: autofocus,
          textCapitalization: caps,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: mono
              ? GoogleFonts.robotoMono(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                )
              : GoogleFonts.outfit(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.outfit(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
            ),
            filled: true,
            fillColor: isDark
                ? const Color(0xFF09090B)
                : theme.colorScheme.onSurface.withValues(alpha: 0.03),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 15,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: theme.dividerColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: primary, width: 1.3),
            ),
          ),
        ),
      ],
    );
  }

  Widget _backPillButton({
    required ThemeData theme,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurfaceVariant,
        side: BorderSide(color: theme.dividerColor),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
      ),
      icon: const Icon(Icons.arrow_back_rounded, size: 15),
      label: Text(
        'Back',
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _nextPillButton({
    required Color primary,
    required Color onPrimary,
    required String label,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton(
      onPressed: enabled ? onPressed : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        disabledBackgroundColor: primary.withValues(alpha: 0.38),
        disabledForegroundColor: onPrimary.withValues(alpha: 0.65),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.arrow_forward_rounded, size: 15),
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
        border: Border.all(color: errColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: errColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.outfit(
                fontSize: 12,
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

class _CreatedTagSummary {
  final String tagCode;
  final String vehicleNumber;
  final String vehicleLabel;
  final bool isPrivacyOn;
  final bool isClaimedPhysical;

  const _CreatedTagSummary({
    required this.tagCode,
    required this.vehicleNumber,
    required this.vehicleLabel,
    required this.isPrivacyOn,
    required this.isClaimedPhysical,
  });
}
