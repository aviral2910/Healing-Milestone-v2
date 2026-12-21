import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:healing_milestones/core/config/env.dart';
import 'package:healing_milestones/core/services/push_notification_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _cacheKey = 'hm_notification_prefs_v1';

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  Map<String, bool> _prefs = {
    'enabled': true,
    'vehicle_qr': true,
    'orders': true,
    'comments': true,
    'reactions': true,
    'community': true,
    'chat': true,
  };

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final cached = sp.getString(_cacheKey);
      if (cached != null) {
        final decoded = jsonDecode(cached);
        if (decoded is Map<String, dynamic> && mounted) {
          setState(() {
            for (final k in _prefs.keys) {
              if (decoded.containsKey(k)) {
                _prefs[k] = decoded[k] == true;
              }
            }
            _loading = false;
          });
        }
      }
    } catch (_) {}

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final idToken = await user.getIdToken();
      final baseUrl = Env.apiUrl.replaceAll(RegExp(r'/+$'), '');
      final resp = await _dio.get(
        '$baseUrl/api/tags-qr/notification-prefs',
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );
      final data = resp.data;
      if (data is Map && data['prefs'] is Map) {
        final serverPrefs = Map<String, dynamic>.from(data['prefs'] as Map);
        final updated = Map<String, bool>.from(_prefs);
        for (final k in updated.keys) {
          if (serverPrefs.containsKey(k)) {
            updated[k] = serverPrefs[k] == true;
          }
        }
        final sp = await SharedPreferences.getInstance();
        await sp.setString(_cacheKey, jsonEncode(updated));
        if (mounted) {
          setState(() {
            _prefs = updated;
            _error = null;
            _loading = false;
          });
        }
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _updatePref(String key, bool value) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in to customize notification settings.'),
        ),
      );
      return;
    }

    final previous = Map<String, bool>.from(_prefs);
    setState(() {
      _prefs[key] = value;
      _saving = true;
      _error = null;
    });

    try {
      final idToken = await user.getIdToken();
      final baseUrl = Env.apiUrl.replaceAll(RegExp(r'/+$'), '');
      await _dio.patch(
        '$baseUrl/api/tags-qr/notification-prefs',
        data: {key: value},
        options: Options(
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
        ),
      );
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_cacheKey, jsonEncode(_prefs));

      // If turning master notifications back ON, ensure device token is synced
      if (key == 'enabled' && value) {
        PushNotificationService.instance.syncDeviceToken();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _prefs = previous;
          _error = 'Could not save preference. Please check your connection.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update notification setting.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildToggleTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String prefKey,
    bool enabled = true,
    String? warningWhenOff,
  }) {
    final theme = Theme.of(context);
    final val = _prefs[prefKey] ?? true;

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.dividerColor.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          children: [
            SwitchListTile.adaptive(
              value: val,
              onChanged: enabled ? (v) => _updatePref(prefKey, v) : null,
              activeTrackColor: const Color(0xFFD4AF37),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              secondary: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              title: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodyMedium?.color
                        ?.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
            if (warningWhenOff != null && !val && enabled)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Colors.amber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warningWhenOff,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.amber.shade200,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final masterOn = _prefs['enabled'] ?? true;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Notification Settings',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFFD4AF37),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFD4AF37)),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),

                // Master Switch Card
                Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFFD4AF37).withValues(alpha: 0.18),
                        theme.colorScheme.surface,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFD4AF37).withValues(alpha: 0.4),
                    ),
                  ),
                  child: SwitchListTile.adaptive(
                    value: masterOn,
                    onChanged: (v) => _updatePref('enabled', v),
                    activeTrackColor: const Color(0xFFD4AF37),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    secondary: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: Color(0xFFD4AF37),
                      ),
                    ),
                    title: Text(
                      'Push Notifications',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      masterOn
                          ? 'Choose which alerts you want to receive below'
                          : 'All app push notifications are paused',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    'CATEGORIES',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: theme.textTheme.bodyMedium?.color
                          ?.withValues(alpha: 0.55),
                    ),
                  ),
                ),

                _buildToggleTile(
                  icon: Icons.directions_car_filled_rounded,
                  iconColor: const Color(0xFFD4AF37),
                  title: 'Vehicle QR & Safety Alerts',
                  subtitle:
                      'Blocked parking, lights on, towing, emergency scans & low call credits',
                  prefKey: 'vehicle_qr',
                  enabled: masterOn,
                  warningWhenOff:
                      'Turning this off pauses instant app push alerts when someone scans your car or bike QR.',
                ),
                _buildToggleTile(
                  icon: Icons.local_shipping_rounded,
                  iconColor: const Color(0xFF8B5CF6),
                  title: 'Sticker Orders & Delivery',
                  subtitle: 'Print, dispatch, AWB tracking & delivery updates',
                  prefKey: 'orders',
                  enabled: masterOn,
                ),
                _buildToggleTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: 'Comments',
                  subtitle: 'When someone comments on your stories or milestones',
                  prefKey: 'comments',
                  enabled: masterOn,
                ),
                _buildToggleTile(
                  icon: Icons.favorite_border_rounded,
                  iconColor: const Color(0xFFF43F5E),
                  title: 'Likes & Reactions',
                  subtitle: 'When someone reacts to your stories or milestones',
                  prefKey: 'reactions',
                  enabled: masterOn,
                ),
                _buildToggleTile(
                  icon: Icons.people_outline_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Followers & Verification',
                  subtitle:
                      'New followers, journey followers & badge verification updates',
                  prefKey: 'community',
                  enabled: masterOn,
                ),
                _buildToggleTile(
                  icon: Icons.mark_chat_unread_outlined,
                  iconColor: const Color(0xFF10B981),
                  title: 'Messages & Chat Requests',
                  subtitle: 'New chat requests and accepted conversations',
                  prefKey: 'chat',
                  enabled: masterOn,
                ),
              ],
            ),
    );
  }
}
