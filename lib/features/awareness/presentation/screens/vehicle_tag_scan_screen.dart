import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/router/app_routes.dart';
import 'vehicle_qr_screen.dart';

/// Native screen opened when a user with the Healing Milestones app scans a
/// Vehicle Safety QR sticker (`https://healingmilestones.in/tag/:id`).
///
/// Handles both flows seamlessly:
/// - **Unclaimed sticker:** 1-tap activation (new vehicle or attach as 2nd QR
///   to an existing vehicle in the signed-in user's account).
/// - **Active sticker:** Direct call / Masked Private Call, instant Push &
///   WhatsApp driver alerts, and ICE emergency details.
class VehicleTagScanScreen extends ConsumerStatefulWidget {
  final String tagCode;

  const VehicleTagScanScreen({super.key, required this.tagCode});

  @override
  ConsumerState<VehicleTagScanScreen> createState() =>
      _VehicleTagScanScreenState();
}

class _VehicleTagScanScreenState extends ConsumerState<VehicleTagScanScreen> {
  static const _reasons = <(String, String, IconData)>[
    ('blocking', 'Blocking Exit / Parking', Icons.local_parking_rounded),
    ('lights_on', 'Lights / Window Open', Icons.lightbulb_outline_rounded),
    ('towing', 'Towing / Security Alert', Icons.warning_amber_rounded),
    ('emergency', 'Urgent Emergency', Icons.emergency_outlined),
    ('other', 'Other Message', Icons.chat_bubble_outline_rounded),
  ];

  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _tagData;
  List<Map<String, dynamic>> _myTags = [];

  // Active tag alert state
  String _selectedReason = 'blocking';
  final _noteCtrl = TextEditingController();
  bool _sendingAlert = false;
  String? _alertSuccess;

  // Unclaimed tag activation state
  final _vehicleNumberCtrl = TextEditingController();
  final _vehicleLabelCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _claiming = false;
  String? _claimError;

  String get _cleanCode => widget.tagCode.trim().toUpperCase();

  bool get _isOwnTag => _myTags.any(
    (t) => (t['tagCode'] as String?)?.toUpperCase() == _cleanCode,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _vehicleNumberCtrl.dispose();
    _vehicleLabelCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _alertSuccess = null;
      _claimError = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      final res = await dio.get('/api/tags-qr/$_cleanCode');
      final data = res.data is Map<String, dynamic>
          ? res.data as Map<String, dynamic>
          : null;

      List<Map<String, dynamic>> mine = [];
      if (FirebaseAuth.instance.currentUser != null) {
        try {
          final mineRes = await dio.get('/api/tags-qr/mine');
          final raw = mineRes.data?['tags'];
          if (raw is List) {
            mine = raw.whereType<Map<String, dynamic>>().toList();
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _tagData = data;
        _myTags = mine;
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

  Future<void> _launchMaskedCallInBrowser() async {
    // Use the Firebase Hosting domain so Android App Links (which claim
    // healingmilestones.in) never intercept and loop back into the Flutter app,
    // and open in full browser so WebRTC microphone permissions work cleanly.
    final uri = Uri.parse(
      'https://healingmilestones-6d4ef.web.app/tag/$_cleanCode',
    );
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      }
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (_) {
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

  Future<void> _claimAsNewVehicle() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      context.push(AppRoutes.login);
      return;
    }
    final plate = _vehicleNumberCtrl.text
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (plate.length < 6) {
      setState(() => _claimError = 'Enter a valid vehicle registration number.');
      return;
    }
    if (phone.replaceAll('+', '').length < 10) {
      setState(() => _claimError = 'Enter a valid 10-digit WhatsApp / phone number.');
      return;
    }

    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      await dio.post(
        '/api/tags-qr/$_cleanCode/claim',
        data: {
          'vehicleNumber': plate,
          if (_vehicleLabelCtrl.text.trim().isNotEmpty)
            'vehicleLabel': _vehicleLabelCtrl.text.trim(),
          'whatsappNumber': phone,
          'showPhone': false,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sticker $_cleanCode activated for $plate!')),
      );
      await _load();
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

  Future<void> _linkToExistingVehicle(
    String sourceTagCode,
    String plate, {
    String? discardTagCode,
  }) async {
    setState(() {
      _claiming = true;
      _claimError = null;
    });
    try {
      final dio = ref.read(apiClientProvider).dio;
      await dio.post(
        '/api/tags-qr/$_cleanCode/claim',
        data: {
          'linkToTagCode': sourceTagCode,
          if (discardTagCode != null) 'discardTagCode': discardTagCode,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            discardTagCode != null
                ? 'Replaced $discardTagCode with $_cleanCode on $plate!'
                : 'Sticker $_cleanCode linked to $plate!',
          ),
        ),
      );
      await _load();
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

  Future<void> _showReplaceQrSheet(
    String plate,
    List<Map<String, dynamic>> qrs,
  ) async {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final sourceCode = (qrs.first['tagCode'] ?? '') as String;

    final chosenToDiscard = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Replace Sticker · $plate',
                  style: GoogleFonts.outfit(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap a QR below to swap it with $_cleanCode.',
                  style: GoogleFonts.lora(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                ...List.generate(qrs.length, (i) {
                  final qCode = (qrs[i]['tagCode'] ?? '') as String;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.04,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: theme.dividerColor),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.pop(ctx, qCode),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.qr_code_2_rounded,
                                  color: accent,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'QR ${i + 1}',
                                      style: GoogleFonts.outfit(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      qCode,
                                      style: GoogleFonts.outfit(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.error.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Replace',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.error,
                                    fontSize: 12,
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
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface,
                      side: BorderSide(color: theme.dividerColor),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (chosenToDiscard != null && mounted) {
      await _linkToExistingVehicle(
        sourceCode,
        plate,
        discardTagCode: chosenToDiscard,
      );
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
              style: GoogleFonts.lora(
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
                  onPressed: () => context.go(AppRoutes.home),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: theme.colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: const Text('Go Home'),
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
                style: GoogleFonts.lora(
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

    // Group ALL existing user vehicles (both 1/2 QRs for linking and 2/2 QRs for replacing)
    final vehicleGroups = <String, List<Map<String, dynamic>>>{};
    for (final t in _myTags) {
      final plate = (t['vehicleNumber'] as String?)?.trim().toUpperCase();
      if (plate != null && plate.isNotEmpty) {
        vehicleGroups.putIfAbsent(plate, () => []).add(t);
      }
    }
    final existingVehicles = vehicleGroups.entries.toList();

    return RefreshIndicator(
      color: accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
        children: [
          _buildIndiaOnlyBanner(theme),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                    'UNCLAIMED STICKER · $_cleanCode',
                    style: GoogleFonts.outfit(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Activate Your Vehicle QR',
                  style: GoogleFonts.outfit(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Link this physical sticker to your car or bike so anyone can reach you privately if needed.',
                  style: GoogleFonts.lora(
                    fontSize: 13,
                    height: 1.5,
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
                  if (existingVehicles.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'LINK OR REPLACE ON AN EXISTING VEHICLE',
                      style: GoogleFonts.outfit(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...existingVehicles.map((entry) {
                      final plate = entry.key;
                      final qrs = entry.value;
                      final isFull = qrs.length >= 2;
                      final firstTag = qrs.first;
                      final sourceCode = firstTag['tagCode'] as String;
                      final label = (firstTag['vehicleLabel'] as String?) ?? '';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.035,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: theme.dividerColor),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            leading: Icon(
                              Icons.directions_car_rounded,
                              color: accent,
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    plate,
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (isFull ? Colors.amber : accent)
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${qrs.length}/2 QRs',
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: isFull ? Colors.amber : accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: label.isNotEmpty
                                ? Text(
                                    label,
                                    style: GoogleFonts.lora(fontSize: 12),
                                  )
                                : null,
                            trailing: TextButton.icon(
                              style: TextButton.styleFrom(
                                backgroundColor: isFull
                                    ? const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.14)
                                    : accent,
                                foregroundColor: isFull
                                    ? const Color(0xFFF59E0B)
                                    : onAccent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              onPressed: _claiming
                                  ? null
                                  : () => isFull
                                      ? _showReplaceQrSheet(plate, qrs)
                                      : _linkToExistingVehicle(
                                          sourceCode,
                                          plate,
                                        ),
                              icon: Icon(
                                isFull
                                    ? Icons.swap_horiz_rounded
                                    : Icons.add_link_rounded,
                                size: 15,
                              ),
                              label: Text(
                                isFull ? 'Swap' : 'Link',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Divider(color: theme.dividerColor)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            'OR NEW VEHICLE',
                            style: GoogleFonts.outfit(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: theme.dividerColor)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  _inputField(
                    theme: theme,
                    controller: _vehicleNumberCtrl,
                    label: 'Vehicle Number',
                    hint: 'e.g. UP32SL9030',
                    caps: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 12),
                  _inputField(
                    theme: theme,
                    controller: _vehicleLabelCtrl,
                    label: 'Vehicle Name (optional)',
                    hint: 'e.g. My Car, Dad\'s Bike',
                  ),
                  const SizedBox(height: 12),
                  _inputField(
                    theme: theme,
                    controller: _phoneCtrl,
                    label: 'WhatsApp / Phone Number',
                    hint: '10-digit mobile number',
                    keyboardType: TextInputType.phone,
                  ),
                  if (_claimError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _claimError!,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _claiming ? null : _claimAsNewVehicle,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: onAccent,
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
                              'Activate Sticker',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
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
                            style: GoogleFonts.lora(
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
                            style: GoogleFonts.lora(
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
                        style: GoogleFonts.lora(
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
                    style: GoogleFonts.lora(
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
                    style: GoogleFonts.lora(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if ((ice['bloodGroup'] as String?)?.isNotEmpty == true)
                    Text(
                      'Blood Group: ${ice['bloodGroup']}',
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (ice['maskedCallAvailable'] == true) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _launchMaskedCallInBrowser,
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
                      style: GoogleFonts.lora(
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
      ..addOval(Rect.fromCircle(center: Offset(12 * s, 11.5 * s), radius: 10.2 * s))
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
