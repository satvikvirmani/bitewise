import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme.dart';

/// Post-order feedback bottom sheet — star rating (1–5) after delivery.
/// Called from order history tile or after order tracking completes.
class FeedbackSheet extends StatefulWidget {
  final String orderId;
  final String restaurantName;
  final String itemName;
  final Future<void> Function(String orderId, int rating) onSubmit;

  const FeedbackSheet({
    super.key,
    required this.orderId,
    required this.restaurantName,
    required this.itemName,
    required this.onSubmit,
  });

  /// Show as a modal bottom sheet — returns the submitted rating or null.
  static Future<int?> show({
    required BuildContext context,
    required String orderId,
    required String restaurantName,
    required String itemName,
    required Future<void> Function(String orderId, int rating) onSubmit,
  }) {
    return showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FeedbackSheet(
        orderId: orderId,
        restaurantName: restaurantName,
        itemName: itemName,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<FeedbackSheet> {
  int _selectedRating = 0;
  bool _isSubmitting = false;
  bool _submitted = false;

  String get _ratingLabel {
    switch (_selectedRating) {
      case 1: return 'Terrible 😞';
      case 2: return 'Bad 😕';
      case 3: return 'Okay 😐';
      case 4: return 'Good 😊';
      case 5: return 'Amazing! 🤩';
      default: return 'Tap a star to rate';
    }
  }

  Future<void> _submit() async {
    if (_selectedRating == 0 || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    HapticFeedback.mediumImpact();

    try {
      await widget.onSubmit(widget.orderId, _selectedRating);
      if (mounted) {
        setState(() => _submitted = true);
        // Auto-close after animation
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.pop(context, _selectedRating);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to submit rating. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24, 8, 24,
        32 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: _submitted ? _buildSuccess() : _buildRatingForm(),
    );
  }

  Widget _buildSuccess() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 20),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, value, child) => Transform.scale(
            scale: value,
            child: child,
          ),
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Center(
              child: Icon(Icons.check_rounded, size: 40, color: AppColors.success),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Thanks for your feedback!',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your rating helps improve BiteWise recommendations.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildRatingForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 8),

        Text(
          'How was your order?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),

        // Order info
        Text(
          '${widget.itemName} from ${widget.restaurantName}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),

        const SizedBox(height: 28),

        // Star rating row — each star ≥ 48px touch target
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (i) {
            final starValue = i + 1;
            final isSelected = starValue <= _selectedRating;

            return Semantics(
              label: '$starValue star${starValue > 1 ? 's' : ''}',
              selected: isSelected,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedRating = starValue);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 52,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.warning.withValues(alpha: 0.12)
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected ? AppColors.warning : Colors.grey.shade200,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: AnimatedScale(
                      scale: isSelected ? 1.2 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        isSelected ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: isSelected ? AppColors.warning : AppColors.textTertiary,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),

        const SizedBox(height: 16),

        // Rating label
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            _ratingLabel,
            key: ValueKey(_selectedRating),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: _selectedRating > 0 ? AppColors.textPrimary : AppColors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: 28),

        // Submit button
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _selectedRating > 0 && !_isSubmitting ? _submit : null,
            child: _isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text('Submit Rating'),
          ),
        ),

        const SizedBox(height: 8),

        // Skip
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Skip',
            style: TextStyle(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
