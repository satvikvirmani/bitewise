import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../features/auth/auth_provider.dart';

/// Order Tracking Screen — full-screen route pushed over tab bar.
/// Polls order status every 30 seconds via Timer.periodic.
class OrderTrackingScreen extends ConsumerStatefulWidget {
  final String orderId;

  const OrderTrackingScreen({super.key, required this.orderId});

  @override
  ConsumerState<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen> {
  Timer? _pollTimer;
  Map<String, dynamic>? _status;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchStatus();
    // Poll every 30 seconds
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) => _fetchStatus());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchStatus() async {
    try {
      final api = ref.read(apiServiceProvider);
      final response = await api.getOrderStatus(widget.orderId);
      if (mounted) {
        setState(() {
          _status = response['order_status'];
          _isLoading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to fetch status';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Tracking'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildError()
                : _buildTracker(),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: AppColors.error),
          const SizedBox(height: 16),
          Text(_error!),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _fetchStatus,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildTracker() {
    final stages = (_status?['stages'] as List?)?.map((s) => Map<String, dynamic>.from(s)).toList() ?? [];
    final eta = _status?['eta_minutes'] ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 32),

          // ETA
          Center(
            child: Column(
              children: [
                Text(
                  '${(eta as num).toInt()} min',
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Estimated delivery time',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 48),

          // Status stepper
          ...stages.asMap().entries.map((entry) {
            final i = entry.key;
            final stage = entry.value;
            final isCompleted = stage['completed'] == true;
            final isActive = !isCompleted && (i == 0 || (stages[i - 1]['completed'] == true));
            final isLast = i == stages.length - 1;

            return _StatusStep(
              title: _formatStageName(stage['name'] as String),
              icon: _getStageIcon(stage['name'] as String),
              isCompleted: isCompleted,
              isActive: isActive,
              isLast: isLast,
            );
          }),

          const Spacer(),

          // Order info
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.receipt_long_outlined, color: AppColors.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order ID',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        _status?['swiggy_order_id'] ?? widget.orderId,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  String _formatStageName(String name) {
    switch (name) {
      case 'confirmed': return 'Order Confirmed';
      case 'preparing': return 'Preparing Food';
      case 'picked_up': return 'Picked Up';
      case 'delivered': return 'Delivered';
      default: return name;
    }
  }

  IconData _getStageIcon(String name) {
    switch (name) {
      case 'confirmed': return Icons.check_circle_outline_rounded;
      case 'preparing': return Icons.restaurant_rounded;
      case 'picked_up': return Icons.delivery_dining_rounded;
      case 'delivered': return Icons.home_rounded;
      default: return Icons.circle_outlined;
    }
  }
}

class _StatusStep extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isCompleted;
  final bool isActive;
  final bool isLast;

  const _StatusStep({
    required this.title,
    required this.icon,
    required this.isCompleted,
    required this.isActive,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final color = isCompleted
        ? AppColors.success
        : isActive
            ? AppColors.primary
            : AppColors.textTertiary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Icon + line
        Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 40,
                color: isCompleted ? AppColors.success.withValues(alpha: 0.3) : Colors.grey.shade200,
              ),
          ],
        ),
        const SizedBox(width: 16),

        // Title
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: isCompleted || isActive ? AppColors.textPrimary : AppColors.textTertiary,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),

        if (isActive) ...[
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
