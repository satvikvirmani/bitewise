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
  final _addressController = TextEditingController();
  String _addressLabel = 'Home';
  String? _selectedAddressId;
  bool _isEnteringNew = false;

  // Preferences state
  String _dietPref = 'both';

  @override
  void initState() {
    super.initState();
    // Pre-select the first synced address if available
    final addresses = ref.read(authProvider).addresses;
    if (addresses.isNotEmpty) {
      _selectedAddressId = addresses.first['id'] as String;
    } else {
      _isEnteringNew = true;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _addressController.dispose();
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
      // Save address if the user opted to enter a new one manually
      if (_isEnteringNew && _addressController.text.trim().isNotEmpty) {
        await api.addAddress(
          fullAddress: _addressController.text.trim(),
          label: _addressLabel,
          isDefault: true,
        );
      } else if (_selectedAddressId != null) {
        // Here we could tell the backend to set this specific address as default,
        // but Swiggy sync already marks the first one as default. We'll leave it as is.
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
    final addresses = ref.watch(authProvider).addresses;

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
                    addresses: addresses,
                    selectedAddressId: _selectedAddressId,
                    isEnteringNew: _isEnteringNew,
                    onAddressSelected: (id) => setState(() {
                      _selectedAddressId = id;
                      _isEnteringNew = false;
                    }),
                    onEnterNewSelected: () => setState(() {
                      _selectedAddressId = null;
                      _isEnteringNew = true;
                    }),
                    controller: _addressController,
                    selectedLabel: _addressLabel,
                    onLabelChanged: (l) => setState(() => _addressLabel = l),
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

class _AddressPage extends StatelessWidget {
  final List<Map<String, dynamic>> addresses;
  final String? selectedAddressId;
  final bool isEnteringNew;
  final ValueChanged<String> onAddressSelected;
  final VoidCallback onEnterNewSelected;

  final TextEditingController controller;
  final String selectedLabel;
  final ValueChanged<String> onLabelChanged;
  final VoidCallback onNext;

  const _AddressPage({
    required this.addresses,
    required this.selectedAddressId,
    required this.isEnteringNew,
    required this.onAddressSelected,
    required this.onEnterNewSelected,
    required this.controller,
    required this.selectedLabel,
    required this.onLabelChanged,
    required this.onNext,
  });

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
            'Set your delivery address so we can find restaurants near you.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),

          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (addresses.isNotEmpty) ...[
                    Text(
                      'Saved Addresses',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...addresses.map((addr) {
                      final isSelected = selectedAddressId == addr['id'];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onAddressSelected(addr['id'] as String);
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.primary.withValues(alpha: 0.08) : Colors.white,
                              border: Border.all(
                                color: isSelected ? AppColors.primary : Colors.grey.shade200,
                                width: isSelected ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  color: isSelected ? AppColors.primary : Colors.grey.shade400,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        addr['label'] ?? 'Address',
                                        style: TextStyle(
                                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                          color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        addr['fullAddress'] ?? '',
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(Icons.check_circle, color: AppColors.primary),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        onEnterNewSelected();
                      },
                      icon: Icon(
                        isEnteringNew ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: isEnteringNew ? AppColors.primary : Colors.grey,
                      ),
                      label: Text(
                        'Enter a new address',
                        style: TextStyle(
                          color: isEnteringNew ? AppColors.primary : AppColors.textSecondary,
                          fontWeight: isEnteringNew ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        alignment: Alignment.centerLeft,
                      ),
                    ),
                  ],

                  if (addresses.isEmpty || isEnteringNew) ...[
                    if (addresses.isNotEmpty) const SizedBox(height: 16),
                    // Address label chips
                    Wrap(
                      spacing: 10,
                      children: ['Home', 'Work', 'Other'].map((label) {
                        final isSelected = selectedLabel == label;
                        return ChoiceChip(
                          label: Text(label),
                          selected: isSelected,
                          onSelected: (_) => onLabelChanged(label),
                          selectedColor: AppColors.primary.withValues(alpha: 0.15),
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.primary : AppColors.textSecondary,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),

                    // Address input
                    TextField(
                      controller: controller,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'Enter your full delivery address',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      textInputAction: TextInputAction.done,
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Next button — in thumb zone
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: onNext,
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
