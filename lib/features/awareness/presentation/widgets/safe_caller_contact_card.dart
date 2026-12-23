import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const String kDefaultCallerVcardUrl =
    'https://healing-milestones-api.onrender.com/api/tags-qr/caller-contact.vcf';

const MethodChannel _kContactCardChannel =
    MethodChannel('com.genesisapps.healingmilestones/contact_card');

Future<void> saveCallerContactCard(
  BuildContext context, {
  required String vcardUrl,
  required String callerNumber,
}) async {
  final uri = Uri.tryParse(vcardUrl);
  if (uri == null) return;

  if (Platform.isAndroid) {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final response = await dio.get<List<int>>(
        vcardUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes != null && bytes.isNotEmpty) {
        final tempDir = await getTemporaryDirectory();
        final vcardDir = Directory('${tempDir.path}/vcards');
        if (!await vcardDir.exists()) {
          await vcardDir.create(recursive: true);
        }
        final file = File('${vcardDir.path}/HealingMilestones.vcf');
        await file.writeAsBytes(bytes, flush: true);
        final opened = await _kContactCardChannel.invokeMethod<bool>(
              'openVcard',
              {
                'path': file.path,
                'name': 'Healing Milestones',
                'phone': callerNumber,
              },
            ) ??
            false;
        if (opened) return;
      }
    } catch (_) {
      // Fall through to browser download fallback below
    }
  }

  final launched = await launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
  );
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open contact card download.'),
      ),
    );
  }
}

Future<void> shareCallerContactCard({
  required String callerNumber,
  required String vcardUrl,
}) async {
  final shareText =
      'Save this Healing Milestones contact ($callerNumber) so masked vehicle & emergency (ICE) calls show as Healing Milestones instead of spam.\n\nTap to save with logo: $vcardUrl';
  try {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    final resp = await dio.get<List<int>>(
      vcardUrl,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = resp.data;
    if (bytes != null && bytes.isNotEmpty) {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/HealingMilestones.vcf');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/vcard')],
          text: shareText,
          subject: 'Healing Milestones',
        ),
      );
      return;
    }
  } catch (_) {
    // Fallback to sharing number + direct link
  }
  await SharePlus.instance.share(
    ShareParams(
      text: shareText,
      subject: 'Healing Milestones',
    ),
  );
}

class SafeCallerContactCard extends StatefulWidget {
  final String callerNumber;
  final String vcardUrl;
  final bool collapsible;
  final bool initiallyExpanded;
  final String subtitle;

  const SafeCallerContactCard({
    super.key,
    required this.callerNumber,
    required this.vcardUrl,
    this.collapsible = false,
    this.initiallyExpanded = false,
    this.subtitle =
        'Masked vehicle & ICE calls come from this number. Save with logo so calls show as Healing Milestones instead of spam.',
  });

  @override
  State<SafeCallerContactCard> createState() => _SafeCallerContactCardState();
}

class _SafeCallerContactCardState extends State<SafeCallerContactCard> {
  late bool _expanded;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.collapsible ? widget.initiallyExpanded : true;
  }

  Future<void> _handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await saveCallerContactCard(
        context,
        vcardUrl: widget.vcardUrl,
        callerNumber: widget.callerNumber,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _handleCopy() {
    Clipboard.setData(ClipboardData(text: widget.callerNumber));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Healing Milestones number copied'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final showExpanded = !widget.collapsible || _expanded;
    final radius = widget.collapsible ? 24.0 : 20.0;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: showExpanded
              ? primary.withValues(alpha: 0.4)
              : theme.dividerColor,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: widget.collapsible
                ? () => setState(() => _expanded = !_expanded)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Save Healing Milestones Contact',
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          widget.callerNumber,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.collapsible)
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Copy number',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: _handleCopy,
                    ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: showExpanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Divider(
                          height: 1,
                          color: theme.dividerColor,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.subtitle,
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (widget.collapsible)
                              IconButton(
                                tooltip: 'Copy number',
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                onPressed: _handleCopy,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _saving ? null : _handleSave,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primary,
                                  foregroundColor: theme.colorScheme.onPrimary,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                ),
                                icon: _saving
                                    ? SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: theme.colorScheme.onPrimary,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person_add_alt_1_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  _saving ? 'Opening...' : 'Save Contact',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  shareCallerContactCard(
                                    callerNumber: widget.callerNumber,
                                    vcardUrl: widget.vcardUrl,
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: theme.colorScheme.onSurface,
                                  side: BorderSide(color: theme.dividerColor),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                ),
                                icon: Icon(
                                  Icons.share_rounded,
                                  size: 16,
                                  color: primary,
                                ),
                                label: Text(
                                  'Share Family',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
