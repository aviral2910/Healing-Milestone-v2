import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/ice_contact_editor.dart';
import '../widgets/safe_caller_contact_card.dart';
import 'vehicle_qr_screen.dart';

/// Native screen opened when a user with the Healing Milestones app scans a
/// Vehicle Safety QR sticker (`https://healingmilestones.in/tag/:id`).
///
/// Handles both flows seamlessly:
/// - **Unclaimed sticker:** 1-tap Link/Replace on an existing vehicle (with
///   optional `forVehicle` pre-selection) OR a guided 4-step activation wizard
///   for a new vehicle.
/// - **Active sticker:** Direct call / Masked Private Call, instant Push &
///   WhatsApp driver alerts, and ICE emergency details.
class VehicleTagScanScreen extends ConsumerStatefulWidget {
  final String tagCode;
  final String? forVehicle;

  const VehicleTagScanScreen({
    super.key,
    required this.tagCode,
    this.forVehicle,
  });

  @override
  ConsumerState<VehicleTagScanScreen> createState() =>
      _VehicleTagScanScreenState();
}

class _VehicleTagScanScreenState extends ConsumerState<VehicleTagScanScreen>
    with WidgetsBindingObserver {
  static const _reasons = <(String, String, IconData)>[
    ('blocking', 'Blocking Exit / Parking', Icons.local_parking_rounded),
    ('lights_on', 'Lights / Window Open', Icons.lightbulb_outline_rounded),
    ('towing', 'Towing / Security Alert', Icons.warning_amber_rounded),
    ('emergency', 'Urgent Emergency', Icons.emergency_outlined),
    ('other', 'Other Message', Icons.chat_bubble_outline_rounded),
  ];

  static const _familyPresets = [
    'My Car',
    'My Bike',
    "Dad's Car",
    "Mom / Wife's Scooter",
    'Family Vehicle',
  ];

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _tagData;
  List<Map<String, dynamic>> _myTags = [];

  // Privacy Shield plan state (Option A: Store-Safe Web-Managed)
  bool _hasPrivacyShield = false;
  bool _privacyMode = false;
  bool _refreshingPlan = false;
  String _maskedCallerNumber = '';
  String _callerVcardUrl = kDefaultCallerVcardUrl;

  // Active tag alert state
  String _selectedReason = 'blocking';
  final _noteCtrl = TextEditingController();
  bool _sendingAlert = false;
  String? _alertSuccess;

  // Unclaimed sticker mode & 4-step wizard state
  bool _linkMode = true; // true = link/replace existing, false = new vehicle
  String _selectedLinkPlate = '';
  bool _replaceSingleQr = false; // for 1/2 QR vehicle: false = keep both, true = replace QR 1
  String _discardTagCode = ''; // for 2/2 QR vehicle: chosen QR to replace

  int _claimStep = 0; // 0: Vehicle, 1: Phone, 2: ICE, 3: Privacy
  final _vehicleNumberCtrl = TextEditingController();
  final _vehicleLabelCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _showIce = true;
  final _iceNameCtrl = TextEditingController();
  final _icePhoneCtrl = TextEditingController();

  bool _claiming = false;
  String? _claimError;
  String? _activationBanner;

  String get _cleanCode => widget.tagCode.trim().toUpperCase();

  bool get _isOwnTag => _myTags.any(
        (t) => (t['tagCode'] as String?)?.toUpperCase() == _cleanCode,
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
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _tagData?['status'] == 'unclaimed' &&
        FirebaseAuth.instance.currentUser != null) {
      _refreshPrivacyPlan(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noteCtrl.dispose();
    _vehicleNumberCtrl.dispose();
    _vehicleLabelCtrl.dispose();
    _phoneCtrl.dispose();
    _iceNameCtrl.dispose();
    _icePhoneCtrl.dispose();
    super.dispose();
  }

  Map<String, List<Map<String, dynamic>>> _buildVehicleGroups(
    List<Map<String, dynamic>> tags,
  ) {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final t in tags) {
      final plate = _normalizeVehicleNumber((t['vehicleNumber'] as String?) ?? '');
      if (plate.isNotEmpty) {
        groups.putIfAbsent(plate, () => []).add(t);
      }
    }
    return groups;
  }

  Future<void> _refreshPrivacyPlan({bool silent = false}) async {
    if (FirebaseAuth.instance.currentUser == null) return;
    if (!silent && mounted) {
      setState(() => _refreshingPlan = true);
    }
    try {
      final dio = ref.read(apiClientProvider).dio;
      final res = await dio.get('/api/tags-qr/privacy-plan');
      final isActive = (res.data?['isActive'] as bool?) ?? false;
      final callerNum =
          (res.data?['maskedCallerNumber'] as String?)?.trim() ?? '';
      final vcardUrl = (res.data?['callerVcardUrl'] as String?)?.trim() ?? '';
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
        if (vcardUrl.isNotEmpty) _callerVcardUrl = vcardUrl;
        _refreshingPlan = false;
      });
    } catch (_) {
      if (mounted) setState(() => _refreshingPlan = false);
    }
  }

  Future<void> _load({bool preserveBanner = false}) async {
    setState(() {
      _loading = true;
      _error = null;
      _alertSuccess = null;
      _claimError = null;
      if (!preserveBanner) _activationBanner = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      final res = await dio.get('/api/tags-qr/$_cleanCode');
      final data = res.data is Map<String, dynamic>
          ? res.data as Map<String, dynamic>
          : null;

      List<Map<String, dynamic>> mine = [];
      bool shieldActive = false;
      String callerNum = '';
      String vcardUrl = kDefaultCallerVcardUrl;

      if (FirebaseAuth.instance.currentUser != null) {
        try {
          final results = await Future.wait([
            dio.get('/api/tags-qr/mine'),
            dio.get('/api/tags-qr/privacy-plan').catchError(
                  (_) => Response(
                    requestOptions:
                        RequestOptions(path: '/api/tags-qr/privacy-plan'),
                    data: null,
                  ),
                ),
          ]);
          final raw = results[0].data?['tags'];
          if (raw is List) {
            mine = raw.whereType<Map<String, dynamic>>().toList();
          }
          final planData = results[1].data;
          if (planData is Map) {
            shieldActive = (planData['isActive'] as bool?) ?? false;
            callerNum =
                (planData['maskedCallerNumber'] as String?)?.trim() ?? '';
            final vu = (planData['callerVcardUrl'] as String?)?.trim() ?? '';
            if (vu.isNotEmpty) vcardUrl = vu;
          }
        } catch (_) {}
      }

      if (!mounted) return;
      final groups = _buildVehicleGroups(mine);
      final targetNorm = _normalizeVehicleNumber(widget.forVehicle ?? '');
      String nextPlate = _selectedLinkPlate;
      if (groups.isNotEmpty) {
        if (targetNorm.isNotEmpty && groups.containsKey(targetNorm)) {
          nextPlate = targetNorm;
        } else if (!groups.containsKey(nextPlate)) {
          nextPlate = groups.keys.first;
        }
      } else {
        nextPlate = '';
      }

      setState(() {
        _tagData = data;
        _myTags = mine;
        _hasPrivacyShield = shieldActive;
        _privacyMode = shieldActive;
        _maskedCallerNumber = callerNum;
        _callerVcardUrl = vcardUrl;
        _linkMode = groups.isNotEmpty;
        _selectedLinkPlate = nextPlate;
        _loading = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? (e.response?.data['detail'] as String?)
          : null;
      setState(() {
        _loading = false;
        _error = detail ?? 'Safety tag "$_cleanCode" could not be found.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load safety tag. Please check your connection.';
      });
    }
  }

  Future<void> _launchPhone(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $clean')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $clean')),
        );
      }
    }
  }

  static const _browserChannel = MethodChannel(
    'com.genesisapps.healingmilestones/browser',
  );

  Future<void> _launchMaskedCallInBrowser({String target = 'driver'}) async {
    // Open the live production domain (healingmilestones.in) directly in a real
    // browser so it always hits the latest App Hosting deploy (with ICE masked
    // calls) and never loops back into this app via Android App Links.
    final query = target == 'ice' ? '?target=ice' : '';
    final liveUri = Uri.parse(
      'https://healingmilestones.in/tag/$_cleanCode$query',
    );

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final opened = await _browserChannel.invokeMethod<bool>(
          'openInBrowser',
          {'url': liveUri.toString()},
        );
        if (opened == true) return;
      } catch (_) {
        // Channel unavailable (e.g. before a full native rebuild) — fall through
      }
    } else {
      try {
        final opened = await launchUrl(
          liveUri,
          mode: LaunchMode.inAppBrowserView,
        );
        if (opened) return;
      } catch (_) {}
    }

    // Fallback: open Firebase Hosting URL externally so Android App Links on
    // healingmilestones.in cannot loop back into the app.
    final fallbackUri = Uri.parse(
      'https://healingmilestones-6d4ef.web.app/tag/$_cleanCode$query',
    );
    try {
      final opened = await launchUrl(
        fallbackUri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {}

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open private call screen. Try sending a Push or WhatsApp alert below.',
          ),
        ),
      );
    }
  }

  Future<void> _sendAlert(String channel) async {
    if (_sendingAlert) return;
    setState(() {
      _sendingAlert = true;
      _alertSuccess = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      await dio.post(
        '/api/tags-qr/$_cleanCode/alert',
        data: {
          'reason': _selectedReason,
          if (_noteCtrl.text.trim().isNotEmpty)
            'message': _noteCtrl.text.trim(),
          'channel': channel,
        },
      );
      if (!mounted) return;
      _noteCtrl.clear();
      setState(() {
        _alertSuccess = channel == 'whatsapp'
            ? 'WhatsApp alert sent privately to the vehicle owner.'
            : 'Instant notification sent privately to the vehicle owner.';
      });
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? (e.response?.data['detail'] as String?)
          : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(detail ?? 'Could not send alert. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingAlert = false);
    }
  }

  void _nextClaimStep() {
    if (_claimStep == 0) {
      if (!_isPlateValid) {
        setState(() {
          _claimError =
              'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
        });
        return;
      }
      setState(() {
        _claimError = null;
        _claimStep = 1;
      });
      return;
    }
    if (_claimStep == 1) {
      if (!_isPhoneValid) {
        setState(() {
          _claimError = 'Enter a valid 10-digit WhatsApp / phone number.';
        });
        return;
      }
      setState(() {
        _claimError = null;
        _claimStep = 2;
      });
      return;
    }
    if (_claimStep == 2) {
      if (!_isIceValid) {
        setState(() {
          _claimError = areIcePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)
              ? "Emergency (ICE) contact number cannot match the vehicle driver's number."
              : 'Enter both emergency contact name and a valid 10-digit phone number (or turn off the toggle to skip).';
        });
        return;
      }
      setState(() {
        _claimError = null;
        _claimStep = 3;
      });
    }
  }

  bool get _canContinueClaimStep {
    switch (_claimStep) {
      case 0:
        return _isPlateValid;
      case 1:
        return _isPhoneValid;
      case 2:
        return _isIceValid;
      default:
        return !_claiming;
    }
  }

  Future<void> _claimAsNewVehicle() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      context.push(AppRoutes.login);
      return;
    }
    final plate = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    final phone = _phoneCtrl.text.trim();
    if (!_vehicleNumberRe.hasMatch(plate)) {
      setState(() {
        _claimStep = 0;
        _claimError =
            'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    if (!_isPhoneValid) {
      setState(() {
        _claimStep = 1;
        _claimError = 'Enter a valid 10-digit WhatsApp / phone number.';
      });
      return;
    }
    if (!_isIceValid) {
      setState(() {
        _claimStep = 2;
        _claimError = areIcePhonesSame(_phoneCtrl.text, _icePhoneCtrl.text)
            ? "Emergency (ICE) contact number cannot match the vehicle driver's number."
            : 'Enter both emergency contact name and a valid 10-digit phone number (or turn off the toggle to skip).';
      });
      return;
    }

    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final usePrivacy = _hasPrivacyShield && _privacyMode;
      final dio = ref.read(apiClientProvider).dio;
      await dio.post(
        '/api/tags-qr/$_cleanCode/claim',
        data: {
          'vehicleNumber': plate,
          if (_vehicleLabelCtrl.text.trim().isNotEmpty)
            'vehicleLabel': _vehicleLabelCtrl.text.trim(),
          'whatsappNumber': phone,
          'showPhone': !usePrivacy,
          'showIce': _showIce,
          if (_showIce && _iceNameCtrl.text.trim().isNotEmpty)
            'iceContactName': _iceNameCtrl.text.trim(),
          if (_showIce && _icePhoneCtrl.text.trim().isNotEmpty)
            'iceContactPhone': _icePhoneCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      _activationBanner =
          'Sticker $_cleanCode is now active on ${_formatIndianPlate(plate)}!';
      await _load(preserveBanner: true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? (e.response?.data['detail'] as String?)
          : null;
      setState(() {
        _claimError = detail ?? 'Could not activate this sticker.';
      });
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  Future<void> _linkToSelectedVehicle(
    List<Map<String, dynamic>> qrs,
    String plate,
  ) async {
    if (qrs.isEmpty) return;
    final isFull = qrs.length >= 2;
    if (isFull && _discardTagCode.isEmpty) {
      setState(() {
        _claimError =
            'This vehicle already has 2 QRs. Pick 1 existing QR below to replace with $_cleanCode.';
      });
      return;
    }

    final firstCode = (qrs.first['tagCode'] ?? '') as String;
    final replaceCode = isFull
        ? _discardTagCode
        : (_replaceSingleQr ? firstCode : null);

    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      await dio.post(
        '/api/tags-qr/$_cleanCode/claim',
        data: {
          'linkToTagCode': firstCode,
          if (replaceCode != null && replaceCode.isNotEmpty)
            'discardTagCode': replaceCode,
        },
      );
      if (!mounted) return;
      final prettyPlate = _formatIndianPlate(plate);
      _activationBanner = replaceCode != null && replaceCode.isNotEmpty
          ? 'Sticker $_cleanCode replaced $replaceCode on $prettyPlate!'
          : 'Sticker $_cleanCode linked as 2nd QR on $prettyPlate (2/2 QRs active)!';
      await _load(preserveBanner: true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? (e.response?.data['detail'] as String?)
          : null;
      setState(() {
        _claimError = detail ?? 'Could not link sticker to $plate.';
      });
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  void _openManageVehicles() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const VehicleQrScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_tagData?['status'] == 'unclaimed' &&
                !_linkMode &&
                _claimStep > 0) {
              setState(() {
                _claimError = null;
                _claimStep -= 1;
              });
              return;
            }
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: Text(
          'Vehicle Safety Tag',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Open in browser',
            icon: const Icon(Icons.open_in_browser_rounded, size: 21),
            onPressed: _launchMaskedCallInBrowser,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: accent))
          : _error != null
              ? _buildErrorState(theme)
              : _buildContent(theme),
    );
  }

  Widget _buildErrorState(ThemeData theme) {
    final accent = theme.colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.qr_code_2_rounded, size: 48, color: accent),
            const SizedBox(height: 14),
            Text(
              'Tag Not Found',
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? 'This safety tag could not be loaded.',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (widget.tagCode.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tag Code: ',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      widget.tagCode.trim().toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () async {
                        final code = widget.tagCode.trim().toUpperCase();
                        await Clipboard.setData(ClipboardData(text: code));
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Copied tag code $code'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.copy_rounded, size: 13, color: accent),
                            const SizedBox(width: 4),
                            Text(
                              'Copy',
                              style: GoogleFonts.outfit(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: _load,
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: const Text('Retry'),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: theme.colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: const Text('Back'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    final status = (_tagData?['status'] as String?) ?? 'unknown';
    if (status == 'unclaimed') {
      return _buildUnclaimedView(theme);
    }
    if (status == 'disabled') {
      return _buildDisabledView(theme);
    }
    return _buildActiveTagView(theme);
  }

  Widget _buildDisabledView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.pause_circle_outline_rounded,
                size: 46,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'Tag Temporarily Paused',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The owner has currently paused alerts for tag $_cleanCode.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (_isOwnTag) ...[
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: _openManageVehicles,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: const Text('Manage My Vehicles'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIndiaOnlyBanner(ThemeData theme) {
    final accent = theme.colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(Icons.public_rounded, size: 16, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Vehicle Safety Tags are currently available in India only (+91).',
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnclaimedView(ThemeData theme) {
    final accent = theme.colorScheme.primary;
    final onAccent = theme.colorScheme.onPrimary;
    final isSignedIn = FirebaseAuth.instance.currentUser != null;

    final vehicleGroups = _buildVehicleGroups(_myTags);
    final existingVehicles = vehicleGroups.entries.toList();
    final showLinkTab = existingVehicles.isNotEmpty;
    final activeLinkMode = showLinkTab && _linkMode;
    final selectedQrs = activeLinkMode
        ? (vehicleGroups[_selectedLinkPlate] ??
            (existingVehicles.isNotEmpty ? existingVehicles.first.value : []))
        : <Map<String, dynamic>>[];
    final selectedPlate = activeLinkMode
        ? (vehicleGroups.containsKey(_selectedLinkPlate)
            ? _selectedLinkPlate
            : (existingVehicles.isNotEmpty ? existingVehicles.first.key : ''))
        : '';

    return RefreshIndicator(
      color: accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          _buildIndiaOnlyBanner(theme),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'PHYSICAL STICKER · $_cleanCode',
                        style: GoogleFonts.outfit(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: accent,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (isSignedIn && !activeLinkMode)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Text(
                          'Step ${_claimStep + 1} of 4',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  activeLinkMode
                      ? 'Attach Physical Sticker'
                      : 'Activate Your Sticker',
                  style: GoogleFonts.outfit(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  activeLinkMode
                      ? 'Link $_cleanCode to an existing vehicle (keep both or replace an older QR in 1 tap).'
                      : 'Complete 4 quick steps to activate sticker $_cleanCode on your vehicle.',
                  style: GoogleFonts.outfit(
                    fontSize: 12.8,
                    height: 1.45,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (!isSignedIn) ...[
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => context.push(AppRoutes.login),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: onAccent,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      child: Text(
                        'Sign In to Activate Sticker',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  if (showLinkTab) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setState(() {
                                _linkMode = true;
                                _claimError = null;
                              }),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: activeLinkMode
                                      ? accent
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Link to Existing',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: activeLinkMode
                                        ? onAccent
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setState(() {
                                _linkMode = false;
                                _claimError = null;
                              }),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: !activeLinkMode
                                      ? accent
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Add New Vehicle',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: !activeLinkMode
                                        ? onAccent
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (activeLinkMode)
                    _buildLinkExistingSection(
                      theme: theme,
                      accent: accent,
                      onAccent: onAccent,
                      existingVehicles: existingVehicles,
                      selectedPlate: selectedPlate,
                      selectedQrs: selectedQrs,
                    )
                  else
                    _buildClaimWizardSection(
                      theme: theme,
                      accent: accent,
                      onAccent: onAccent,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkExistingSection({
    required ThemeData theme,
    required Color accent,
    required Color onAccent,
    required List<MapEntry<String, List<Map<String, dynamic>>>> existingVehicles,
    required String selectedPlate,
    required List<Map<String, dynamic>> selectedQrs,
  }) {
    final isFull = selectedQrs.length >= 2;
    final firstCode = selectedQrs.isNotEmpty
        ? (selectedQrs.first['tagCode'] ?? '').toString()
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SELECT VEHICLE (MAX 2 QRS PER VEHICLE)',
          style: GoogleFonts.outfit(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        ...existingVehicles.map((entry) {
          final plate = entry.key;
          final qrs = entry.value;
          final label = (qrs.first['vehicleLabel'] as String?)?.trim() ?? '';
          final isSelected = plate == selectedPlate;
          final full = qrs.length >= 2;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: isSelected
                  ? accent.withValues(alpha: 0.10)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.03),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isSelected ? accent : theme.dividerColor,
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() {
                  _selectedLinkPlate = plate;
                  _discardTagCode = '';
                  _replaceSingleQr = false;
                  _claimError = null;
                }),
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: isSelected
                            ? accent
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label.isNotEmpty
                                  ? '$label · ${_formatIndianPlate(plate)}'
                                  : _formatIndianPlate(plate),
                              style: GoogleFonts.outfit(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Active QRs: ${qrs.map((t) => t['tagCode']).join(', ')}',
                              style: GoogleFonts.outfit(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (full
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFF22C55E))
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${qrs.length}/2 QRs',
                          style: GoogleFonts.outfit(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: full
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF22C55E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),

        // 1/2 QRs vehicle -> 1-tap Keep Both vs Replace QR 1
        if (selectedQrs.length == 1) ...[
          const SizedBox(height: 10),
          Text(
            'HOW SHOULD WE ATTACH $_cleanCode?',
            style: GoogleFonts.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          _attachModeTile(
            theme: theme,
            accent: accent,
            selected: !_replaceSingleQr,
            title: 'Keep both active (2/2 QRs)',
            subtitle:
                'Great for front + rear windshield or keeping $firstCode as backup.',
            onTap: () => setState(() {
              _replaceSingleQr = false;
              _claimError = null;
            }),
          ),
          const SizedBox(height: 8),
          _attachModeTile(
            theme: theme,
            accent: accent,
            selected: _replaceSingleQr,
            title: 'Replace old QR ($firstCode)',
            subtitle:
                'Retires temporary/old QR $firstCode and switches this vehicle to sticker $_cleanCode in 1 tap.',
            onTap: () => setState(() {
              _replaceSingleQr = true;
              _claimError = null;
            }),
          ),
        ],

        // 2/2 QRs vehicle -> pick which QR to replace
        if (isFull) ...[
          const SizedBox(height: 10),
          Text(
            'VEHICLE AT 2/2 QRS · PICK 1 QR TO REPLACE',
            style: GoogleFonts.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: const Color(0xFFF59E0B),
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(selectedQrs.length, (i) {
            final qCode = (selectedQrs[i]['tagCode'] ?? '').toString();
            final picked = _discardTagCode == qCode;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _attachModeTile(
                theme: theme,
                accent: const Color(0xFFF59E0B),
                selected: picked,
                title: 'Replace QR ${i + 1} ($qCode)',
                subtitle: 'Retires $qCode and activates $_cleanCode in its place.',
                onTap: () => setState(() {
                  _discardTagCode = qCode;
                  _claimError = null;
                }),
              ),
            );
          }),
        ],

        if (_claimError != null) ...[
          const SizedBox(height: 10),
          Text(
            _claimError!,
            style: GoogleFonts.outfit(
              color: theme.colorScheme.error,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _claiming
                ? null
                : () => _linkToSelectedVehicle(selectedQrs, selectedPlate),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: onAccent,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: _claiming
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: onAccent,
                    ),
                  )
                : Text(
                    isFull || _replaceSingleQr
                        ? 'Replace & Activate Sticker'
                        : 'Link Sticker as 2nd QR',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _attachModeTile({
    required ThemeData theme,
    required Color accent,
    required bool selected,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.10)
          : theme.colorScheme.onSurface.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? accent : theme.dividerColor,
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_off_rounded,
                size: 19,
                color: selected ? accent : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.outfit(
                        fontSize: 11.8,
                        height: 1.35,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClaimWizardSection({
    required ThemeData theme,
    required Color accent,
    required Color onAccent,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final shieldActive = _hasPrivacyShield && _privacyMode;
    final hasPlateInput = _vehicleNumberCtrl.text.trim().isNotEmpty;
    final hasPhoneInput = _phoneCtrl.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 4-segment pill progress bar (matching Web)
        Row(
          children: List.generate(4, (i) {
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: 5,
                margin: EdgeInsets.only(right: i < 3 ? 7 : 0),
                decoration: BoxDecoration(
                  color: i <= _claimStep
                      ? accent
                      : theme.colorScheme.onSurface.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 18),

        if (_claimStep == 0) ...[
          Text(
            'Which vehicle is this sticker for?',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Enter the registration number for sticker $_cleanCode and an optional nickname.',
            style: GoogleFonts.outfit(
              fontSize: 12.2,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          _webStyledInput(
            theme: theme,
            accent: accent,
            isDark: isDark,
            controller: _vehicleNumberCtrl,
            label: 'Vehicle Number *',
            hint: 'e.g. KA01AB1234 or 22BH1234AA',
            caps: TextCapitalization.characters,
            mono: true,
            onChanged: (_) => setState(() {
              if (_claimError != null) _claimError = null;
            }),
          ),
          if (hasPlateInput && !_isPlateValid) ...[
            const SizedBox(height: 5),
            Text(
              'Enter a valid plate format (e.g. KA01AB1234 or 22BH1234AA).',
              style: GoogleFonts.outfit(
                fontSize: 11.2,
                color: const Color(0xFFFBBF24),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Who drives this? (Quick label for family vehicles)',
            style: GoogleFonts.outfit(
              fontSize: 11.8,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _familyPresets.map((preset) {
              final selected = _vehicleLabelCtrl.text.trim() == preset;
              return InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => setState(() {
                  _vehicleLabelCtrl.text = selected ? '' : preset;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12.5,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient:
                        selected ? AppTheme.primaryGradient(context) : null,
                    color: selected ? null : accent.withValues(alpha: 0.11),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFFF3D878)
                          : accent.withValues(alpha: 0.30),
                    ),
                  ),
                  child: Text(
                    preset,
                    style: GoogleFonts.outfit(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? onAccent : accent,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          _webStyledInput(
            theme: theme,
            accent: accent,
            isDark: isDark,
            controller: _vehicleLabelCtrl,
            label: 'Vehicle Nickname (Optional)',
            hint: "e.g. White Swift or Dad's Bike",
            onChanged: (_) => setState(() {}),
          ),
        ] else if (_claimStep == 1) ...[
          Text(
            'Where should sticker alerts go?',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Enter the driver's WhatsApp / phone number — can be your parent's, spouse's, or your own (kept hidden with Privacy Shield).",
            style: GoogleFonts.outfit(
              fontSize: 12.2,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          _webStyledInput(
            theme: theme,
            accent: accent,
            isDark: isDark,
            controller: _phoneCtrl,
            label: 'WhatsApp / Phone Number *',
            hint: 'e.g. +91 98765 43210',
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {
              if (_claimError != null) _claimError = null;
            }),
          ),
          if (hasPhoneInput && !_isPhoneValid) ...[
            const SizedBox(height: 5),
            Text(
              'Enter at least 10 digits for a valid phone number.',
              style: GoogleFonts.outfit(
                fontSize: 11.2,
                color: const Color(0xFFFBBF24),
              ),
            ),
          ],
        ] else if (_claimStep == 2) ...[
          Text(
            'Add Emergency (ICE) Contact',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'In an accident or urgent road emergency, passersby can reach a family member in 1 tap. Fill in the details below (or switch off to skip).',
            style: GoogleFonts.outfit(
              fontSize: 12.2,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          IceContactEditor(
            showIce: _showIce,
            onToggleShowIce: (v) => setState(() {
              _showIce = v;
              if (_claimError != null) _claimError = null;
            }),
            nameController: _iceNameCtrl,
            phoneController: _icePhoneCtrl,
            driverPhone: _phoneCtrl.text,
            suggestions: collectIceSuggestions(
              _myTags,
              currentDriverPhone: _phoneCtrl.text,
            ),
            onChanged: () => setState(() {
              if (_claimError != null) _claimError = null;
            }),
          ),
        ] else ...[
          Text(
            'Choose Privacy for Your Sticker',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'You can toggle Privacy Shield ON or OFF anytime from your dashboard.',
            style: GoogleFonts.outfit(
              fontSize: 12.2,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF09090B)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: shieldActive
                    ? accent.withValues(alpha: 0.45)
                    : theme.dividerColor,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Privacy Shield (Hide Phone Number)',
                            style: GoogleFonts.outfit(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            shieldActive
                                ? 'ON — Your phone number stays 100% hidden. Scanners reach you via masked calls & private alerts.'
                                : 'OFF (Direct Mode) — Scanners see a direct Call & WhatsApp button with your real number.',
                            style: GoogleFonts.outfit(
                              fontSize: 11.2,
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
                      activeTrackColor: accent,
                      onChanged: _hasPrivacyShield
                          ? (v) => setState(() => _privacyMode = v)
                          : null,
                    ),
                  ],
                ),
                if (!_hasPrivacyShield) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: 0.30)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Want to hide your phone & WhatsApp number?',
                          style: GoogleFonts.outfit(
                            fontSize: 11.8,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text.rich(
                          TextSpan(
                            style: GoogleFonts.outfit(
                              fontSize: 11.2,
                              height: 1.4,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            children: [
                              const TextSpan(
                                text: 'Privacy Shield is managed on ',
                              ),
                              TextSpan(
                                text: 'healingmilestones.in/tag',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                              const TextSpan(
                                text: ' (web) and syncs automatically here.',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _refreshingPlan
                              ? null
                              : () => _refreshPrivacyPlan(silent: false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accent,
                            side: BorderSide(
                              color: accent.withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          icon: _refreshingPlan
                              ? SizedBox(
                                  width: 11,
                                  height: 11,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: accent,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 13),
                          label: Text(
                            _refreshingPlan ? 'Checking...' : 'Refresh Status',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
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
            const SizedBox(height: 10),
            SafeCallerContactCard(
              callerNumber: _maskedCallerNumber,
              vcardUrl: _callerVcardUrl,
            ),
          ],
        ],

        if (_claimError != null) ...[
          const SizedBox(height: 10),
          Text(
            _claimError!,
            style: GoogleFonts.outfit(
              color: theme.colorScheme.error,
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: _claimStep > 0
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.end,
          children: [
            if (_claimStep > 0)
              OutlinedButton.icon(
                onPressed: _claiming
                    ? null
                    : () => setState(() {
                          _claimError = null;
                          _claimStep -= 1;
                        }),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  side: BorderSide(color: theme.dividerColor),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                icon: const Icon(Icons.arrow_back_rounded, size: 15),
                label: Text(
                  'Back',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ElevatedButton(
              onPressed: _claimStep < 3
                  ? (_canContinueClaimStep ? _nextClaimStep : null)
                  : (_claiming ? null : _claimAsNewVehicle),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: onAccent,
                disabledBackgroundColor: accent.withValues(alpha: 0.35),
                disabledForegroundColor: onAccent.withValues(alpha: 0.7),
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: _claiming
                  ? SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: onAccent,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _claimStep < 3 ? 'Next' : 'Activate Sticker',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        if (_claimStep < 3) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward_rounded, size: 15),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _webStyledInput({
    required ThemeData theme,
    required Color accent,
    required bool isDark,
    required TextEditingController controller,
    required String label,
    required String hint,
    TextCapitalization caps = TextCapitalization.none,
    TextInputType keyboardType = TextInputType.text,
    bool mono = false,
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
          textCapitalization: caps,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: mono
              ? GoogleFonts.robotoMono(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                )
              : GoogleFonts.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.outfit(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
              fontSize: 13.5,
            ),
            filled: true,
            fillColor: isDark
                ? const Color(0xFF09090B)
                : theme.colorScheme.onSurface.withValues(alpha: 0.03),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: theme.dividerColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: accent, width: 1.3),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveTagView(ThemeData theme) {
    final accent = theme.colorScheme.primary;
    final onAccent = theme.colorScheme.onPrimary;
    final isDark = theme.brightness == Brightness.dark;
    final vehicleLabel =
        (_tagData?['vehicleLabel'] as String?)?.trim().isNotEmpty == true
            ? (_tagData!['vehicleLabel'] as String).trim()
            : 'Vehicle Owner';
    final dndActive = _tagData?['dndActive'] == true;
    final privacyProtected = _tagData?['privacyProtected'] == true;
    final contactPhone = _tagData?['contactPhone'] as String?;
    final maskedCallAvailable = _tagData?['maskedCallAvailable'] == true;
    final ice = _tagData?['ice'] is Map<String, dynamic>
        ? _tagData!['ice'] as Map<String, dynamic>
        : null;

    return RefreshIndicator(
      color: accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 44),
        children: [
          if (_activationBanner != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E).withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF22C55E),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sticker Activated!',
                          style: GoogleFonts.outfit(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF22C55E),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _activationBanner!,
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop(true);
                        } else {
                          _openManageVehicles();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF22C55E),
                        foregroundColor: Colors.black,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: Text(
                        'Go to My Vehicles',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Luxury Pass Hero Card (Healing Milestones OLED / Editorial aesthetic)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: theme.dividerColor, width: 1),
              gradient: RadialGradient(
                center: const Alignment(0, -0.7),
                radius: 1.1,
                colors: [
                  accent.withValues(alpha: isDark ? 0.14 : 0.08),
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
                        color: accent.withValues(alpha: isDark ? 0.16 : 0.11),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.28),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            privacyProtected
                                ? Icons.shield_outlined
                                : Icons.verified_outlined,
                            size: 13,
                            color: accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            privacyProtected
                                ? 'PRIVACY SHIELD ON'
                                : 'DIRECT CONTACT',
                            style: GoogleFonts.outfit(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: accent,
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
                      child: Text(
                        'INDIA · +91',
                        style: GoogleFonts.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(
                        Icons.directions_car_filled_rounded,
                        color: accent,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vehicleLabel,
                            style: GoogleFonts.outfit(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Tag ID · $_cleanCode',
                            style: GoogleFonts.outfit(
                              fontSize: 12.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (dndActive) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bedtime_outlined,
                          color: Color(0xFFF59E0B),
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Owner is in Do Not Disturb mode right now. Calls and alerts are temporarily paused.',
                            style: GoogleFonts.outfit(
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 20),
                  if (contactPhone != null && contactPhone.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _launchPhone(contactPhone),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: onAccent,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(Icons.call_rounded, size: 19),
                        label: Text(
                          'Call Vehicle Owner',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    )
                  else if (maskedCallAvailable)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _launchMaskedCallInBrowser,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: onAccent,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(Icons.phone_in_talk_rounded, size: 19),
                        label: Text(
                          'Call Owner Privately (Masked)',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.04,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Text(
                        'Direct phone calls are private on this tag. Use Quick Alert below to notify the owner instantly.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
                if (_isOwnTag) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openManageVehicles,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                        side: BorderSide(color: theme.dividerColor),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: Text(
                        'Manage My Vehicle Tag',
                        style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (!dndActive) ...[
            const SizedBox(height: 16),
            // Instant Private Alert Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Send Quick Alert',
                    style: GoogleFonts.outfit(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Notify the owner without revealing your phone number.',
                    style: GoogleFonts.outfit(
                      fontSize: 12.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _reasons.map((r) {
                      final selected = _selectedReason == r.$1;
                      return ChoiceChip(
                        selected: selected,
                        label: Text(
                          r.$2,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? onAccent
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        avatar: Icon(
                          r.$3,
                          size: 16,
                          color: selected ? onAccent : accent,
                        ),
                        selectedColor: accent,
                        backgroundColor: theme.colorScheme.onSurface.withValues(
                          alpha: 0.05,
                        ),
                        side: BorderSide(
                          color: selected ? accent : theme.dividerColor,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedReason = r.$1),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  _inputField(
                    theme: theme,
                    controller: _noteCtrl,
                    label: 'Optional note',
                    hint: 'e.g. Near Gate 2, please move for 2 mins',
                  ),
                  if (_alertSuccess != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF22C55E),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _alertSuccess!,
                              style: GoogleFonts.outfit(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF22C55E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _sendingAlert
                              ? null
                              : () => _sendAlert('notification'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: onAccent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          icon: const Icon(
                            Icons.notifications_active_outlined,
                            size: 17,
                          ),
                          label: Text(
                            'Push Alert',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _sendingAlert
                              ? null
                              : () => _sendAlert('whatsapp'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366)
                                .withValues(alpha: 0.12),
                            foregroundColor: const Color(0xFF25D366),
                            side: BorderSide(
                              color: const Color(0xFF25D366)
                                  .withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          icon: const _WhatsAppIcon(size: 18),
                          label: Text(
                            'WhatsApp',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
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

          if (ice != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: theme.colorScheme.error.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.medical_services_outlined,
                        color: theme.colorScheme.error,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'In Case of Emergency (ICE)',
                          style: GoogleFonts.outfit(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.error.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                theme.colorScheme.error.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'EMERGENCIES ONLY',
                          style: GoogleFonts.outfit(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Please call this family contact only in a genuine accident or medical emergency — use the parking alerts above for routine issues.',
                    style: GoogleFonts.outfit(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (ice['maskedCallAvailable'] == true) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _launchMaskedCallInBrowser(target: 'ice'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                        label: Text(
                          'Call Emergency Contact (Masked)',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ] else if ((ice['contactPhone'] as String?)?.isNotEmpty ==
                      true) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _launchPhone(ice['contactPhone'] as String),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(Icons.call_rounded, size: 18),
                        label: Text(
                          'Call Emergency Contact',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ] else if (ice['hasContact'] == true) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Masked emergency calling is currently unavailable — use Quick Alert above.',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _inputField({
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
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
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

/// Crisp vector WhatsApp logo (official #25D366 speech bubble + white handset).
class _WhatsAppIcon extends StatelessWidget {
  final double size;
  const _WhatsAppIcon({this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _WhatsAppPainter(),
    );
  }
}

class _WhatsAppPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final bgPaint = Paint()
      ..color = const Color(0xFF25D366)
      ..style = PaintingStyle.fill;

    // Speech bubble circle + bottom-left tail
    final bubble = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(12 * s, 11.5 * s), radius: 10.2 * s),
      )
      ..moveTo(4.6 * s, 17.6 * s)
      ..lineTo(2.4 * s, 22.0 * s)
      ..lineTo(7.3 * s, 20.4 * s)
      ..close();
    canvas.drawPath(bubble, bgPaint);

    // Classic white phone handset silhouette inside
    final phonePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final phone = Path()
      ..moveTo(8.6 * s, 6.8 * s)
      ..cubicTo(8.3 * s, 6.8 * s, 7.8 * s, 6.9 * s, 7.4 * s, 7.4 * s)
      ..cubicTo(7.0 * s, 7.8 * s, 6.1 * s, 8.7 * s, 6.1 * s, 10.5 * s)
      ..cubicTo(6.1 * s, 12.3 * s, 7.4 * s, 14.1 * s, 7.6 * s, 14.3 * s)
      ..cubicTo(7.8 * s, 14.6 * s, 10.1 * s, 18.2 * s, 13.8 * s, 19.6 * s)
      ..cubicTo(16.8 * s, 20.8 * s, 17.5 * s, 20.5 * s, 18.1 * s, 20.4 * s)
      ..cubicTo(18.8 * s, 20.3 * s, 20.2 * s, 19.5 * s, 20.5 * s, 18.7 * s)
      ..cubicTo(20.8 * s, 17.8 * s, 20.8 * s, 17.1 * s, 20.7 * s, 16.9 * s)
      ..cubicTo(20.6 * s, 16.7 * s, 20.3 * s, 16.6 * s, 19.9 * s, 16.4 * s)
      ..cubicTo(19.5 * s, 16.2 * s, 17.5 * s, 15.2 * s, 17.1 * s, 15.1 * s)
      ..cubicTo(16.7 * s, 14.9 * s, 16.4 * s, 14.9 * s, 16.1 * s, 15.3 * s)
      ..cubicTo(15.8 * s, 15.8 * s, 15.0 * s, 16.7 * s, 14.8 * s, 17.0 * s)
      ..cubicTo(14.5 * s, 17.3 * s, 14.3 * s, 17.3 * s, 13.9 * s, 17.1 * s)
      ..cubicTo(13.5 * s, 16.9 * s, 12.1 * s, 16.4 * s, 10.5 * s, 15.0 * s)
      ..cubicTo(9.3 * s, 13.9 * s, 8.5 * s, 12.6 * s, 8.2 * s, 12.1 * s)
      ..cubicTo(8.0 * s, 11.7 * s, 8.2 * s, 11.5 * s, 8.4 * s, 11.3 * s)
      ..cubicTo(8.6 * s, 11.1 * s, 8.8 * s, 10.8 * s, 9.0 * s, 10.5 * s)
      ..cubicTo(9.2 * s, 10.2 * s, 9.3 * s, 10.0 * s, 9.4 * s, 9.7 * s)
      ..cubicTo(9.5 * s, 9.4 * s, 9.5 * s, 9.2 * s, 9.4 * s, 9.0 * s)
      ..cubicTo(9.3 * s, 8.8 * s, 8.5 * s, 6.8 * s, 8.6 * s, 6.8 * s)
      ..close();
    canvas.drawPath(phone, phonePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
