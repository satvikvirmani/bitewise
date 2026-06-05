import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_provider.dart';
import '../../config/theme.dart';

/// Onboarding Flow — 2-step setup after first login.
/// Step 1: Delivery address · Step 2: Dietary preferences
class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // Address state
  Map<String, dynamic>? _selectedAddress;

  // Preferences state
  String _dietPref = 'both';

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _completeOnboarding() async {
    HapticFeedback.mediumImpact();

    final api = ref.read(apiServiceProvider);

    try {
      // Save address if provided
      if (_selectedAddress != null) {
        await api.addAddress(
          fullAddress: _selectedAddress!['full_address'],
          label: _selectedAddress!['label'] ?? 'Home',
          isDefault: true,
        );
      }

      // Save diet preference
      await api.updateProfile(dietPref: _dietPref);

      // Mark onboarding complete
      await ref.read(authProvider.notifier).completeOnboarding();
    } catch (e) {
      // Still complete onboarding even if API fails — user can update later
      debugPrint('Onboarding: API call failed — $e');
      await ref.read(authProvider.notifier).completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Progress indicator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              child: Row(
                children: [
                  _ProgressDot(active: true),
                  const SizedBox(width: 8),
                  _ProgressDot(active: _currentPage >= 1),
                  const Spacer(),
                  TextButton(
                    onPressed: _completeOnboarding,
                    child: Text(
                      'Skip',
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Pages
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (i) => setState(() => _currentPage = i),
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _AddressPage(
                    selectedAddress: _selectedAddress,
                    onAddressSelected: (addr) => setState(() => _selectedAddress = addr),
                    onNext: _nextPage,
                  ),
                  _PreferencesPage(
                    selectedPref: _dietPref,
                    onPrefChanged: (p) => setState(() => _dietPref = p),
                    onComplete: _completeOnboarding,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressDot extends StatelessWidget {
  final bool active;
  const _ProgressDot({required this.active});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: active ? 32 : 12,
      height: 6,
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.primary.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

// ─── Step 1: Address Setup ─────────────────────────────────────────

class _AddressPage extends ConsumerStatefulWidget {
  final Map<String, dynamic>? selectedAddress;
  final ValueChanged<Map<String, dynamic>> onAddressSelected;
  final VoidCallback onNext;

  const _AddressPage({
    required this.selectedAddress,
    required this.onAddressSelected,
    required this.onNext,
  });

  @override
  ConsumerState<_AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends ConsumerState<_AddressPage> {
  List<dynamic>? _addresses;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchAddresses();
  }

  Future<void> _fetchAddresses() async {
    try {
      final api = ref.read(apiServiceProvider);
      final addresses = await api.fetchSwiggyAddresses();
      
      if (mounted) {
        setState(() {
          _addresses = addresses;
          _isLoading = false;
        });

        // Auto-select first address if available
        if (addresses.isNotEmpty && widget.selectedAddress == null) {
          widget.onAddressSelected(addresses.first);
        }
      }
    } catch (e) {
      debugPrint('Fetch Address Error: $e');
      if (mounted) {
        setState(() {
          _error = 'Failed to load addresses from Swiggy.';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          const Text('📍', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 16),
          Text(
            'Where should we\ndeliver?',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Choose a saved address from your Swiggy account.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),

          // Address list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      )
                    : _addresses!.isEmpty
                        ? const Center(
                            child: Text(
                              'No saved addresses found on Swiggy.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _addresses!.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final addr = _addresses![index];
                              final isSelected = widget.selectedAddress?['id'] == addr['id'];

                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onAddressSelected(addr);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.primary.withValues(alpha: 0.08)
                                        : Colors.grey.shade50,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isSelected ? AppColors.primary : Colors.grey.shade200,
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              addr['label'] ?? 'Saved Address',
                                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                                color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              addr['full_address'] ?? '',
                                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                color: AppColors.textSecondary,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Padding(
                                          padding: EdgeInsets.only(left: 12),
                                          child: Icon(Icons.check_circle_rounded, color: AppColors.primary),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          
          const SizedBox(height: 16),

          // Next button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: widget.selectedAddress != null ? widget.onNext : null,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Continue'),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ─── Step 2: Dietary Preferences ──────────────────────────────────

class _PreferencesPage extends StatelessWidget {
  final String selectedPref;
  final ValueChanged<String> onPrefChanged;
  final VoidCallback onComplete;

  const _PreferencesPage({
    required this.selectedPref,
    required this.onPrefChanged,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          const Text('🥗', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 16),
          Text(
            'What\'s your\npreference?',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'We\'ll use this to filter results by default. You can change it anytime.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 40),

          // Diet preference options
          _DietOption(
            emoji: '🥬',
            title: 'Vegetarian',
            subtitle: 'Only vegetarian options',
            value: 'veg',
            selected: selectedPref == 'veg',
            onTap: () => onPrefChanged('veg'),
          ),
          const SizedBox(height: 12),
          _DietOption(
            emoji: '🍗',
            title: 'Non-Vegetarian',
            subtitle: 'All food options',
            value: 'non_veg',
            selected: selectedPref == 'non_veg',
            onTap: () => onPrefChanged('non_veg'),
          ),
          const SizedBox(height: 12),
          _DietOption(
            emoji: '🍽️',
            title: 'Both',
            subtitle: 'Show everything',
            value: 'both',
            selected: selectedPref == 'both',
            onTap: () => onPrefChanged('both'),
          ),

          const Spacer(),

          // Complete button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: onComplete,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Get Started'),
                  SizedBox(width: 8),
                  Icon(Icons.restaurant_rounded, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _DietOption extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  const _DietOption({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$title — $subtitle',
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.08)
                : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primary : Colors.grey.shade200,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 24),
            ],
          ),
        ),
      ),
    );
  }
}
