import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/network/api_client.dart';
import 'create_vehicle_tag_screen.dart';
import '../widgets/ice_contact_editor.dart';
import 'vehicle_tag_scan_screen.dart';

class VehicleQrScreen extends ConsumerStatefulWidget {
  const VehicleQrScreen({super.key});

  @override
  ConsumerState<VehicleQrScreen> createState() => _VehicleQrScreenState();
}

class _VehicleQrScreenState extends ConsumerState<VehicleQrScreen> {
  bool _loading = true;
  bool _savingDnd = false;
  String? _error;
  List<Map<String, dynamic>> _tags = [];
  Map<String, dynamic>? _privacyPlan;
  final Set<String> _expandedAlerts = {};

  static const _dndOptions = <(int, String)>[
    (10, '10 min'),
    (20, '20 min'),
    (30, '30 min'),
    (40, '40 min'),
    (50, '50 min'),
    (60, '1 hr'),
    (120, '2 hrs'),
    (180, '3 hrs'),
    (360, '6 hrs'),
  ];

  bool get _hasPrivacyShield => (_privacyPlan?['isActive'] as bool?) ?? false;

  String get _planDisplayName {
    if (!_hasPrivacyShield) return 'Free Direct Mode';
    switch (_privacyPlan?['planType']) {
      case 'privacy_pro':
        return 'Shield Ultra';
      case 'privacy_plus':
        return 'Shield Pro';
      case 'privacy_starter':
        return 'Shield Plus';
      default:
        return 'Privacy Shield';
    }
  }

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  Future<void> _loadTags({bool silent = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _tags = [];
        _privacyPlan = null;
      });
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final dio = ref.read(apiClientProvider).dio;
      final results = await Future.wait([
        dio.get('/api/tags-qr/mine'),
        dio.get('/api/tags-qr/privacy-plan').catchError((_) => Response(
              requestOptions: RequestOptions(path: '/api/tags-qr/privacy-plan'),
              data: null,
            )),
      ]);
      final raw = results[0].data?['tags'];
      final planRaw = results[1].data;
      if (!mounted) return;
      setState(() {
        _tags = raw is List
            ? raw.whereType<Map<String, dynamic>>().toList()
            : [];
        _privacyPlan =
            planRaw is Map<String, dynamic> ? planRaw : _privacyPlan;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load vehicle tags.';
      });
    }
  }

  String _formatDndUntil(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $ampm';
  }

  Future<void> _setVehicleDnd({
    required String tagCode,
    String? vehicleNumber,
    required int durationMinutes,
  }) async {
    if (_savingDnd) return;
    setState(() {
      _savingDnd = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).dio.post(
        '/api/tags-qr/vehicle-dnd',
        data: {
          if (vehicleNumber != null && vehicleNumber.isNotEmpty)
            'vehicleNumber': vehicleNumber,
          'tagCode': tagCode,
          'durationMinutes': durationMinutes,
        },
      );
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not update DND Mode. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _savingDnd = false);
    }
  }

  Future<void> _openDndSheet({
    required String tagCode,
    String? vehicleNumber,
    required String displayTitle,
  }) async {
    int selectedMinutes = 30;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selectedLabel = _dndOptions
              .firstWhere(
                (o) => o.$1 == selectedMinutes,
                orElse: () => (30, '30 min'),
              )
              .$2;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.nightlight_round, color: Colors.indigoAccent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enable DND Mode',
                            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            displayTitle,
                            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                  color: Colors.indigoAccent,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Temporarily pauses parking alerts & calls for all QRs on this vehicle. Auto-resumes automatically (Emergency ICE stays visible).',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.4,
                  children: _dndOptions.map((opt) {
                    final active = selectedMinutes == opt.$1;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          setSheetState(() => selectedMinutes = opt.$1),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: active
                              ? Colors.indigoAccent.withValues(alpha: 0.22)
                              : Theme.of(ctx).cardColor,
                          border: Border.all(
                            color: active
                                ? Colors.indigoAccent
                                : Theme.of(ctx).dividerColor,
                          ),
                        ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: active ? Colors.indigoAccent : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _savingDnd
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            await _setVehicleDnd(
                              tagCode: tagCode,
                              vehicleNumber: vehicleNumber,
                              durationMinutes: selectedMinutes,
                            );
                          },
                    icon: const Icon(Icons.nightlight_round, size: 18),
                    label: Text('Turn On DND ($selectedLabel)'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteUnassignedTag(String code) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Unassigned QR?'),
        content: Text(
          'This will permanently remove $code from your account. You can only delete unassigned QRs.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).dio.post('/api/tags-qr/$code/discard');
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not delete QR. Please try again.');
      }
    }
  }

  void _showPrivacyShieldInfoSheet() {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.shield_outlined, color: primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Privacy Shield',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Privacy Shield keeps your phone number and emergency (ICE) contact hidden on your Vehicle QR scan page, enabling private alerts and masked voice calling.',
                style: GoogleFonts.lora(
                  fontSize: 13.5,
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: primary.withValues(alpha: 0.25)),
                ),
                child: Text(
                  'Privacy Shield plans and call credits are managed on your Healing Milestones web account (healingmilestones.in/tag). Once active on your account, it syncs automatically here.',
                  style: GoogleFonts.outfit(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _loadTags(silent: true);
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: const Text('Refresh Status'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: const Text('Got it'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCreateWizard() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CreateVehicleTagScreen(),
      ),
    );
    if (created == true) {
      await _loadTags(silent: true);
    }
  }

  Future<void> _openQrScanner() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const _VehicleQrScannerScreen(),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehicleTagScanScreen(tagCode: code),
      ),
    );
    if (mounted) {
      await _loadTags(silent: true);
    }
  }

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  Future<void> _releaseTag(String code, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Release / Unlink Sticker?'),
        content: Text(
          'Releasing $displayName ($code) unlinks it from your vehicle and moves it to Unassigned Stickers. The QR code remains yours so you can reassign it anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Release Sticker'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).dio.post('/api/tags-qr/$code/release');
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not release sticker. Please try again.');
      }
    }
  }

  Widget _sheetField({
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
        color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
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
              letterSpacing: 0.5,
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
              fontSize: 14.5,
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

  Future<void> _openEditSheet(
    Map<String, dynamic> tag, {
    bool focusIce = false,
  }) async {
    final code = (tag['tagCode'] ?? '') as String;
    final vehicleNumCtrl = TextEditingController(
      text: (tag['vehicleNumber'] ?? '') as String,
    );
    final labelCtrl =
        TextEditingController(text: (tag['vehicleLabel'] ?? '') as String);
    final phoneCtrl =
        TextEditingController(text: (tag['whatsappNumber'] ?? '') as String);
    String iceBloodGroup = (tag['iceBloodGroup'] ?? '') as String;
    final iceNameCtrl =
        TextEditingController(text: (tag['iceContactName'] ?? '') as String);
    final icePhoneCtrl =
        TextEditingController(text: (tag['iceContactPhone'] ?? '') as String);
    bool privacyMode = !((tag['showPhone'] as bool?) ?? false);
    bool showIce = focusIce ? true : ((tag['showIce'] as bool?) ?? false);
    bool saving = false;
    String? sheetError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetTheme = Theme.of(ctx);
          final accent = sheetTheme.colorScheme.primary;
          final isReassign = ((tag['vehicleNumber'] ?? '') as String).isEmpty;
          return Material(
            color: sheetTheme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: sheetTheme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      isReassign ? 'Reassign Sticker' : 'Edit Vehicle Tag',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isReassign
                          ? 'Link sticker $code to a car or bike.'
                          : 'Changes automatically sync across all QR stickers on this vehicle.',
                      style: GoogleFonts.lora(
                        fontSize: 12.5,
                        color: sheetTheme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _sheetField(
                      theme: sheetTheme,
                      controller: vehicleNumCtrl,
                      label: 'VEHICLE NUMBER *',
                      hint: 'e.g. UP32SL9030',
                      caps: TextCapitalization.characters,
                      onChanged: (_) {
                        if (sheetError != null) {
                          setSheetState(() => sheetError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _sheetField(
                      theme: sheetTheme,
                      controller: labelCtrl,
                      label: 'VEHICLE NAME (OPTIONAL)',
                      hint: "e.g. Garud or Dad's Car",
                    ),
                    const SizedBox(height: 12),
                    _sheetField(
                      theme: sheetTheme,
                      controller: phoneCtrl,
                      label: 'WHATSAPP / PHONE NUMBER *',
                      hint: '10-digit +91 mobile number',
                      keyboardType: TextInputType.phone,
                      onChanged: (_) {
                        if (sheetError != null) {
                          setSheetState(() => sheetError = null);
                        }
                      },
                    ),
                    if (sheetError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        sheetError!,
                        style: TextStyle(
                          color: sheetTheme.colorScheme.error,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Material(
                      color: sheetTheme.colorScheme.onSurface.withValues(
                        alpha: 0.04,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: sheetTheme.dividerColor),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Privacy Shield',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            'Hide my actual number from scanners',
                            style: GoogleFonts.lora(fontSize: 12),
                          ),
                          value: privacyMode,
                          onChanged: (v) {
                            if (v && !_hasPrivacyShield) {
                              _showPrivacyShieldInfoSheet();
                              return;
                            }
                            setSheetState(() => privacyMode = v);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    IceContactEditor(
                      showIce: showIce,
                      onToggleShowIce: (v) => setSheetState(() => showIce = v),
                      nameController: iceNameCtrl,
                      phoneController: icePhoneCtrl,
                      bloodGroup: iceBloodGroup,
                      onBloodGroupChanged: (bg) =>
                          setSheetState(() => iceBloodGroup = bg),
                      driverPhone: phoneCtrl.text,
                      suggestions: collectIceSuggestions(
                        _tags,
                        currentDriverPhone: phoneCtrl.text,
                        excludeTagCode: code,
                      ),
                      onChanged: () => setSheetState(() {
                        if (sheetError != null) sheetError = null;
                      }),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: sheetTheme.colorScheme.onPrimary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        onPressed: saving
                            ? null
                            : () async {
                                final normalized = _normalizeVehicleNumber(
                                  vehicleNumCtrl.text,
                                );
                                if (!_vehicleNumberRe.hasMatch(normalized)) {
                                  setSheetState(() {
                                    sheetError =
                                        'Enter a valid vehicle number (e.g. KA01AB1234).';
                                  });
                                  return;
                                }
                                final phoneDigits = phoneCtrl.text.replaceAll(
                                  RegExp(r'\D'),
                                  '',
                                );
                                if (phoneDigits.length < 10) {
                                  setSheetState(() {
                                    sheetError =
                                        'Enter a valid 10-digit WhatsApp / phone number.';
                                  });
                                  return;
                                }
                                if (showIce &&
                                    areIcePhonesSame(
                                      phoneCtrl.text,
                                      icePhoneCtrl.text,
                                    )) {
                                  setSheetState(() {
                                    sheetError =
                                        'Emergency (ICE) contact number cannot be the same as this vehicle driver\'s contact number.';
                                  });
                                  return;
                                }
                                setSheetState(() => saving = true);
                                try {
                                  await ref.read(apiClientProvider).dio.patch(
                                    '/api/tags-qr/$code',
                                    data: {
                                      'vehicleNumber': normalized,
                                      'vehicleLabel': labelCtrl.text.trim(),
                                      'whatsappNumber': phoneCtrl.text.trim(),
                                      'showPhone': !privacyMode,
                                      'showIce': showIce,
                                      'iceBloodGroup': iceBloodGroup.trim(),
                                      'iceContactName': iceNameCtrl.text.trim(),
                                      'iceContactPhone':
                                          icePhoneCtrl.text.trim(),
                                      if (isReassign) 'isActive': true,
                                    },
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _loadTags(silent: true);
                                } catch (_) {
                                  setSheetState(() {
                                    saving = false;
                                    sheetError = 'Could not update tag.';
                                  });
                                }
                              },
                        child: Text(
                          saving ? 'Saving...' : 'Save Changes',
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
          );
        },
      ),
    );
  }

  Future<void> _patchVehicleTags(
    List<String> tagCodes,
    Map<String, dynamic> data,
  ) async {
    if (tagCodes.isEmpty) return;
    final codeSet = tagCodes.map((c) => c.toUpperCase()).toSet();
    final previousTags =
        _tags.map((t) => Map<String, dynamic>.from(t)).toList();

    // Optimistic local state update — zero full-page loading flash!
    setState(() {
      _tags = _tags.map((t) {
        final c = ((t['tagCode'] ?? '') as String).toUpperCase();
        if (!codeSet.contains(c)) return t;
        return {...t, ...data};
      }).toList();
    });

    try {
      final dio = ref.read(apiClientProvider).dio;
      await Future.wait(
        tagCodes.map((c) => dio.patch('/api/tags-qr/$c', data: data)),
      );
      await _loadTags(silent: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _tags = previousTags);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update vehicle tag.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Vehicle QR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Scan Vehicle QR',
            onPressed: _openQrScanner,
          ),
          if (user != null)
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded),
              tooltip: 'Generate New Tag',
              onPressed: _openCreateWizard,
            ),
        ],
      ),
      body: user == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Please sign in to create or manage your Vehicle Safety QR tags.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              color: primary,
              onRefresh: _loadTags,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 44),
                children: [
                  // Luxury Membership & Region Hero Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: theme.dividerColor, width: 1),
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.75),
                        radius: 1.15,
                        colors: [
                          primary.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.14
                                : 0.08,
                          ),
                          theme.colorScheme.surface,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.3),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _hasPrivacyShield
                                        ? Icons.shield_outlined
                                        : Icons.qr_code_2_rounded,
                                    size: 13,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _planDisplayName.toUpperCase(),
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.9,
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.public_rounded,
                                    size: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'INDIA ONLY · +91',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Vehicle Safety Tags',
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Let anyone reach you privately about parking, lights, or emergencies without exposing your phone number.',
                          style: GoogleFonts.lora(
                            fontSize: 12.5,
                            height: 1.45,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_privacyPlan != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.035,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: theme.dividerColor.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      Text(
                                        'VEHICLE SLOTS',
                                        style: GoogleFonts.outfit(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.9,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${_privacyPlan?['usedQrSlots'] ?? 0} / ${_privacyPlan?['maxQrSlots'] ?? 2}',
                                        style: GoogleFonts.outfit(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 26,
                                  color: theme.dividerColor,
                                ),
                                Expanded(
                                  child: Column(
                                    children: [
                                      Text(
                                        _hasPrivacyShield
                                            ? 'MASKED CALLS'
                                            : 'CALL MODE',
                                        style: GoogleFonts.outfit(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.9,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _hasPrivacyShield
                                            ? '${_privacyPlan?['totalCallsRemaining'] ?? 0} left'
                                            : 'Direct',
                                        style: GoogleFonts.outfit(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: _hasPrivacyShield
                                              ? primary
                                              : theme.colorScheme.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Low Masked Calls Warning Banner (< 2 calls or < 1 per vehicle)
                          Builder(
                            builder: (_) {
                              if (!_hasPrivacyShield) {
                                return const SizedBox.shrink();
                              }
                              final callsLeft =
                                  (_privacyPlan?['totalCallsRemaining'] as num?)
                                          ?.toInt() ??
                                      0;
                              final vehicleCount = _tags
                                  .map((t) =>
                                      (t['vehicleNumber'] as String?)?.trim() ??
                                      '')
                                  .where((v) => v.isNotEmpty)
                                  .toSet()
                                  .length;
                              final threshold =
                                  vehicleCount > 2 ? vehicleCount : 2;
                              if (callsLeft >= threshold) {
                                return const SizedBox.shrink();
                              }
                              final isZero = callsLeft == 0;
                              final alertColor = isZero
                                  ? theme.colorScheme.error
                                  : const Color(0xFFF59E0B);
                              return Container(
                                margin: const EdgeInsets.only(top: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: alertColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: alertColor.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      isZero
                                          ? Icons.error_outline_rounded
                                          : Icons.warning_amber_rounded,
                                      size: 18,
                                      color: alertColor,
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        isZero
                                            ? '0 masked calls left — masked driver & emergency (ICE) calls won\'t connect until you top up on healingmilestones.in/tag.'
                                            : 'Low masked calls ($callsLeft left${vehicleCount > 1 ? ' across $vehicleCount vehicles' : ''}). Keep at least 2 calls (or 1 per vehicle) so masked driver & ICE calls stay active.',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          height: 1.4,
                                          color: alertColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _openCreateWizard,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primary,
                              foregroundColor: theme.colorScheme.onPrimary,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: Text(
                              'Add Vehicle / Family Tag',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_loading)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: CircularProgressIndicator(color: primary),
                      ),
                    )
                  else if (_tags.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.directions_car_outlined,
                            size: 38,
                            color: primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No vehicle tags yet',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap "Add Vehicle / Family Tag" above to create your first QR safety sticker.',
                            style: GoogleFonts.lora(
                              fontSize: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Group assigned QR tags by vehicleNumber so 2 QRs on the
                    // same car/bike appear together inside ONE unified card.
                    ...(() {
                      final assigned = _tags
                          .where(
                            (tag) =>
                                (tag['isAssigned'] as bool? ?? true) &&
                                ((tag['vehicleNumber'] ?? '') as String)
                                    .isNotEmpty,
                          )
                          .toList();
                      final groups = <String, List<Map<String, dynamic>>>{};
                      for (final t in assigned) {
                        final key = ((t['vehicleNumber'] ?? t['tagCode'] ?? '')
                                as String)
                            .trim()
                            .toUpperCase();
                        groups.putIfAbsent(key, () => []).add(t);
                      }
                      return groups.entries.map((entry) {
                        final qrs = entry.value;
                        final tag = qrs.first;
                        final code = (tag['tagCode'] ?? '') as String;
                        final vehicleNumber =
                            (tag['vehicleNumber'] ?? '') as String;
                        final label = (tag['vehicleLabel'] ?? '') as String;
                        final phone = (tag['whatsappNumber'] ?? '') as String;
                        final displayTitle = vehicleNumber.isNotEmpty
                            ? vehicleNumber
                            : (label.isNotEmpty ? label : code);
                        final isActive =
                            qrs.any((q) => (q['isActive'] as bool?) ?? true);
                        final dndActive =
                            qrs.any((q) => (q['dndActive'] as bool?) ?? false);
                        final dndUntil = qrs
                            .map((q) => q['dndUntil'] as String?)
                            .firstWhere(
                              (u) => u != null && u.isNotEmpty,
                              orElse: () => null,
                            );
                        final showPhone = (tag['showPhone'] as bool?) ?? false;
                        final allAlerts = qrs
                            .expand(
                              (q) => (q['alerts'] as List<dynamic>? ?? const []),
                            )
                            .toList();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: theme.dividerColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Unified Vehicle Header
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              displayTitle,
                                              style: GoogleFonts.outfit(
                                                fontSize: 19,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3,
                                              ),
                                            ),
                                            if (vehicleNumber.isNotEmpty &&
                                                label.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: primary.withValues(
                                                    alpha: 0.14,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  label,
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: primary,
                                                  ),
                                                ),
                                              ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: theme
                                                    .colorScheme.onSurface
                                                    .withValues(alpha: 0.06),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Text(
                                                '${qrs.length}/2 QRs',
                                                style: GoogleFonts.outfit(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (phone.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.phone_outlined,
                                                size: 13,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                phone,
                                                style: GoogleFonts.outfit(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (tag['showIce'] != true ||
                                          ((tag['iceContactPhone'] as String?)
                                                  ?.trim()
                                                  .isEmpty ??
                                              true)) ...[
                                        OutlinedButton.icon(
                                          onPressed: () => _openEditSheet(
                                            tag,
                                            focusIce: true,
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                theme.colorScheme.error,
                                            side: BorderSide(
                                              color: theme.colorScheme.error
                                                  .withValues(alpha: 0.45),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.medical_services_outlined,
                                            size: 13,
                                          ),
                                          label: Text(
                                            '+ ICE',
                                            style: GoogleFonts.outfit(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      OutlinedButton.icon(
                                        onPressed: () => _openEditSheet(tag),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              theme.colorScheme.onSurface,
                                          side: BorderSide(
                                            color: theme.dividerColor,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 14,
                                        ),
                                        label: Text(
                                          'Edit',
                                          style: GoogleFonts.outfit(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              // Stacked QR tiles for this vehicle (1 or 2 QRs)
                              Column(
                                children: List.generate(qrs.length, (idx) {
                                  final q = qrs[idx];
                                  final qCode = (q['tagCode'] ?? '') as String;
                                  final qUrl =
                                      'https://healingmilestones.in/tag/$qCode';
                                  return Container(
                                    margin: EdgeInsets.only(
                                      bottom: idx < qrs.length - 1 ? 10 : 0,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.035),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: theme.dividerColor,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        GestureDetector(
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    VehicleTagScanScreen(
                                                  tagCode: qCode,
                                                ),
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(5),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: QrImageView(
                                              data: qUrl,
                                              size: 62,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'QR ${idx + 1}',
                                                style: GoogleFonts.outfit(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.6,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                qCode,
                                                style: GoogleFonts.outfit(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  color: primary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    onTap: () {
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) =>
                                                              VehicleTagScanScreen(
                                                            tagCode: qCode,
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: 2,
                                                      ),
                                                      child: Text(
                                                        'Preview',
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 10,
                                                    ),
                                                    child: Text(
                                                      '·',
                                                      style: TextStyle(
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ),
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    onTap: () => _releaseTag(
                                                      qCode,
                                                      displayTitle,
                                                    ),
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: 2,
                                                      ),
                                                      child: Text(
                                                        'Unlink',
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: theme
                                                              .colorScheme
                                                              .error,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 14),
                              // Dedicated Privacy Shield ON/OFF Toggle Row
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: !showPhone
                                      ? primary.withValues(alpha: 0.1)
                                      : theme.colorScheme.onSurface
                                          .withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: !showPhone
                                        ? primary.withValues(alpha: 0.35)
                                        : theme.dividerColor,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      !showPhone
                                          ? Icons.shield_outlined
                                          : Icons.phone_outlined,
                                      size: 18,
                                      color: !showPhone
                                          ? primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            !showPhone
                                                ? 'Privacy Shield ON'
                                                : 'Privacy Shield OFF',
                                            style: GoogleFonts.outfit(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: !showPhone
                                                  ? primary
                                                  : theme.colorScheme.onSurface,
                                            ),
                                          ),
                                          Text(
                                            !showPhone
                                                ? 'Numbers hidden · Masked driver & ICE calls'
                                                : 'Direct call · Phone numbers visible on scan',
                                            style: GoogleFonts.lora(
                                              fontSize: 11,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: !showPhone,
                                      activeThumbColor: primary,
                                      onChanged: (turnOn) {
                                        if (turnOn && !_hasPrivacyShield) {
                                          _showPrivacyShieldInfoSheet();
                                          return;
                                        }
                                        _patchVehicleTags(
                                          qrs
                                              .map((q) =>
                                                  (q['tagCode'] ?? '') as String)
                                              .where((c) => c.isNotEmpty)
                                              .toList(),
                                          {'showPhone': !turnOn},
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Active & DND Controls (syncs all QRs on this vehicle)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _controlPill(
                                    theme: theme,
                                    icon: isActive
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.pause_circle_outline_rounded,
                                    label: isActive ? 'Active' : 'Paused',
                                    active: isActive,
                                    activeColor: const Color(0xFF22C55E),
                                    onTap: () => _patchVehicleTags(
                                      qrs
                                          .map((q) => (q['tagCode'] ?? '') as String)
                                          .where((c) => c.isNotEmpty)
                                          .toList(),
                                      {'isActive': !isActive},
                                    ),
                                  ),
                                  _controlPill(
                                    theme: theme,
                                    icon: Icons.bedtime_outlined,
                                    label: dndActive
                                        ? 'DND · ${_formatDndUntil(dndUntil)}'
                                        : 'DND Off',
                                    active: dndActive,
                                    activeColor: const Color(0xFFF59E0B),
                                    onTap: _savingDnd
                                        ? null
                                        : () {
                                            if (!dndActive) {
                                              _openDndSheet(
                                                tagCode: code,
                                                vehicleNumber: vehicleNumber,
                                                displayTitle: displayTitle,
                                              );
                                            } else {
                                              _setVehicleDnd(
                                                tagCode: code,
                                                vehicleNumber: vehicleNumber,
                                                durationMinutes: 0,
                                              );
                                            }
                                          },
                                  ),
                                ],
                              ),
                              if (allAlerts.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Divider(height: 1, color: theme.dividerColor),
                                const SizedBox(height: 6),
                                Builder(
                                  builder: (context) {
                                    final isAlertsOpen =
                                        _expandedAlerts.contains(entry.key);
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          onTap: () {
                                            setState(() {
                                              if (isAlertsOpen) {
                                                _expandedAlerts
                                                    .remove(entry.key);
                                              } else {
                                                _expandedAlerts.add(entry.key);
                                              }
                                            });
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons
                                                      .notifications_none_rounded,
                                                  size: 15,
                                                  color: primary,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'RECENT ALERTS (${allAlerts.length})',
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.9,
                                                    color: primary,
                                                  ),
                                                ),
                                                const Spacer(),
                                                AnimatedRotation(
                                                  turns:
                                                      isAlertsOpen ? 0.5 : 0.0,
                                                  duration: const Duration(
                                                    milliseconds: 200,
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .keyboard_arrow_down_rounded,
                                                    size: 19,
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        AnimatedSize(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          alignment: Alignment.topCenter,
                                          child: isAlertsOpen
                                              ? Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    top: 4,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: allAlerts
                                                        .take(10)
                                                        .map((a) {
                                                      final m = a
                                                          as Map<String,
                                                              dynamic>;
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          bottom: 6,
                                                        ),
                                                        child: Text(
                                                          '• ${m['reasonLabel'] ?? m['reason']}${m['message'] != null ? ' — "${m['message']}"' : ''}',
                                                          style:
                                                              GoogleFonts.lora(
                                                            fontSize: 12.5,
                                                            height: 1.4,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      );
                                                    }).toList(),
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        );
                      }).toList();
                    })(),
                    if (_tags.any(
                      (tag) =>
                          tag['isAssigned'] == false ||
                          ((tag['vehicleNumber'] ?? '') as String).isEmpty,
                    )) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Unassigned / Released Stickers',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Still owned by your account — reassign any sticker to a vehicle anytime.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      ..._tags
                          .where(
                            (tag) =>
                                tag['isAssigned'] == false ||
                                ((tag['vehicleNumber'] ?? '') as String)
                                    .isEmpty,
                          )
                          .map((tag) {
                        final code = (tag['tagCode'] ?? '') as String;
                        final url = 'https://healingmilestones.in/tag/$code';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: QrImageView(data: url, size: 54),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      code,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        color: primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'Unassigned • Ready to reuse',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton(
                                onPressed: () => _openEditSheet(tag),
                                child: const Text('Reassign'),
                              ),
                              IconButton(
                                tooltip: 'Delete unassigned QR',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                ),
                                onPressed: () => _deleteUnassignedTag(code),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _controlPill({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required bool active,
    required Color activeColor,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.14)
              : theme.colorScheme.onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active
                ? activeColor.withValues(alpha: 0.4)
                : theme.dividerColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? activeColor : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: active ? activeColor : theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleQrScannerScreen extends StatefulWidget {
  const _VehicleQrScannerScreen();

  @override
  State<_VehicleQrScannerScreen> createState() =>
      _VehicleQrScannerScreenState();
}

class _VehicleQrScannerScreenState extends State<_VehicleQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _extractTagCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final tagIdx = uri.pathSegments.indexWhere(
        (s) => s.toLowerCase() == 'tag',
      );
      if (tagIdx != -1 && tagIdx + 1 < uri.pathSegments.length) {
        final candidate = uri.pathSegments[tagIdx + 1].trim().toUpperCase();
        if (RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(candidate)) {
          return candidate;
        }
      }
    }
    final upper = trimmed.toUpperCase();
    if (RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(upper)) {
      return upper;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Scan Vehicle QR',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on_rounded),
            tooltip: 'Toggle Flash',
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final val = barcode.rawValue;
                if (val == null) continue;
                final code = _extractTagCode(val);
                if (code != null) {
                  _handled = true;
                  Navigator.of(context).pop(code);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: primary, width: 2.5),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 44,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: primary.withValues(alpha: 0.4)),
              ),
              child: Text(
                'Point your camera at a Healing Milestones Vehicle Safety QR sticker to alert the owner or activate it.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
