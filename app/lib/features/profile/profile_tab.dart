import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_provider.dart';
import '../../config/theme.dart';

/// Profile Tab — preferences, addresses, and logout.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            // ─── User Info ──────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryLight],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Center(
                      child: Text(
                        (user?['name'] as String?)?.characters.first.toUpperCase() ?? 'B',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?['name'] ?? 'BiteWise User',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user?['email'] ?? 'user@example.com',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),
            const Divider(),

            // ─── Diet Preference ────────────────────────────────
            _SectionHeader(title: 'Dietary Preference'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _DietToggle(
                currentPref: user?['dietPref'] ?? 'both',
                onChanged: (pref) async {
                  HapticFeedback.selectionClick();
                  final api = ref.read(apiServiceProvider);
                  try {
                    await api.updateProfile(dietPref: pref);
                    // Refresh auth state to get updated user
                    ref.read(authProvider.notifier).checkSession();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Failed to update preference')),
                      );
                    }
                  }
                },
              ),
            ),

            const SizedBox(height: 16),
            const Divider(),

            // ─── Settings ───────────────────────────────────────
            _SectionHeader(title: 'Settings'),
            _SettingsTile(
              icon: Icons.location_on_outlined,
              title: 'Delivery Addresses',
              subtitle: 'Manage your saved addresses',
              onTap: () {
                // TODO: Navigate to address management
              },
            ),
            _SettingsTile(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'Order updates & offers',
              onTap: () {
                // TODO: Navigate to notification settings
              },
            ),
            _SettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'Help & Support',
              subtitle: 'FAQ & contact us',
              onTap: () {
                // TODO: Help screen
              },
            ),

            const SizedBox(height: 16),
            const Divider(),

            // ─── App Info ───────────────────────────────────────
            _SectionHeader(title: 'About'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'BiteWise v1.0.0 · MVP',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),

            const SizedBox(height: 24),

            // ─── Logout ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: OutlinedButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  _showLogoutDialog(context, ref);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout_rounded, size: 20),
                    SizedBox(width: 8),
                    Text('Logout'),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Logout?'),
        content: const Text('You\'ll need to log in again with Swiggy.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(authProvider.notifier).logout();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          letterSpacing: 1.2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DietToggle extends StatelessWidget {
  final String currentPref;
  final ValueChanged<String> onChanged;

  const _DietToggle({required this.currentPref, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'veg', label: Text('Veg'), icon: Icon(Icons.eco_rounded, size: 18)),
        ButtonSegment(value: 'non_veg', label: Text('Non-Veg'), icon: Icon(Icons.restaurant_rounded, size: 18)),
        ButtonSegment(value: 'both', label: Text('Both'), icon: Icon(Icons.all_inclusive_rounded, size: 18)),
      ],
      selected: {currentPref},
      onSelectionChanged: (values) => onChanged(values.first),
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: AppColors.primary.withValues(alpha: 0.12),
        selectedForegroundColor: AppColors.primary,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$title — $subtitle',
      button: true,
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.textSecondary, size: 22),
        ),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      ),
    );
  }
}
