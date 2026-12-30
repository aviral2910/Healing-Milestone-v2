import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:healing_milestones/logo/healing_milestone_logo.dart';

class QrSharePreview extends StatefulWidget {
  final String id;
  final String shareUrl;
  final String shareText;
  final String qrBottomText;
  final String? badge;
  final String? title;
  final String? subtitle;

  const QrSharePreview({
    super.key,
    required this.id,
    required this.shareUrl,
    required this.shareText,
    required this.qrBottomText,
    this.badge,
    this.title,
    this.subtitle,
  });

  @override
  State<QrSharePreview> createState() => _QrSharePreviewState();
}

class _QrSharePreviewState extends State<QrSharePreview> {
  final ScreenshotController _screenshotController = ScreenshotController();
  bool _isSharing = false;

  String get _shareCaption {
    final text = widget.shareText.trim();
    final url = widget.shareUrl.trim();
    if (url.isEmpty) return text;
    if (text.isEmpty) return url;
    if (text.contains(url)) return text;
    return '$text\n\n$url';
  }

  Future<void> _shareQrCode() async {
    setState(() {
      _isSharing = true;
    });

    try {
      final image = await _screenshotController.capture(
        delay: const Duration(milliseconds: 20),
        pixelRatio: 3.0,
      );
      if (image == null) return;

      final directory = await getTemporaryDirectory();
      final safeId = widget.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final imagePath = await File('${directory.path}/qr_$safeId.png').create();
      await imagePath.writeAsBytes(image);

      final xFile = XFile(imagePath.path, mimeType: 'image/png');
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: _shareCaption,
          subject: (widget.title?.trim().isNotEmpty == true)
              ? '${widget.title!.trim()} · Healing Milestones'
              : 'Healing Milestones',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sharing QR Code: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final surfaceLight =
        theme.cardTheme.color ?? theme.colorScheme.surfaceContainerHighest;
    final hasBadge = widget.badge?.trim().isNotEmpty == true;
    final hasTitle = widget.title?.trim().isNotEmpty == true;
    final hasSubtitle = widget.subtitle?.trim().isNotEmpty == true;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.12 : 0.08,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 36),
                  Text(
                    'Share QR Code',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Captured shareable QR card (includes title/header context + high-EC QR)
              Screenshot(
                controller: _screenshotController,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surfaceLight,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.08 : 0.06,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasBadge) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.16 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            widget.badge!.trim().toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 10,
                              letterSpacing: 0.85,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (hasTitle) ...[
                        Text(
                          widget.title!.trim(),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (hasSubtitle) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.subtitle!.trim(),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],

                      // Level-H error correction (30%) + quiet zone + crisp contrast
                      // so every camera scanner decodes reliably even with center logo.
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.10),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            QrImageView(
                              data: widget.shareUrl,
                              version: QrVersions.auto,
                              errorCorrectionLevel: QrErrorCorrectLevel.H,
                              size: 210.0,
                              padding: const EdgeInsets.all(6),
                              backgroundColor: Colors.white,
                              gapless: true,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Colors.black,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Colors.black,
                              ),
                            ),
                            Container(
                              width: 44,
                              height: 44,
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: ClipOval(
                                child: Image.asset(
                                  'assets/logo.png',
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const HealingMilestonesStaticLogoWidget(
                        logoSize: 32.0,
                        showText: true,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.qrBottomText,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),
              ElevatedButton.icon(
                onPressed: _isSharing ? null : _shareQrCode,
                icon: _isSharing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : Icon(
                        Icons.ios_share_rounded,
                        size: 19,
                        color: theme.colorScheme.onPrimary,
                      ),
                label: Text(
                  _isSharing ? 'Sharing...' : 'Share QR Image',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  backgroundColor: primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
