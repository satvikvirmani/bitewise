import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../features/auth/auth_provider.dart';
import '../../shared/services/api_service.dart';
import '../../shared/widgets/feedback_sheet.dart';
import 'package:intl/intl.dart';

// ─── History Provider ────────────────────────────────────────────

class HistoryNotifier extends StateNotifier<AsyncValue<List<Map<String, dynamic>>>> {
  final ApiService _api;

  HistoryNotifier(this._api) : super(const AsyncValue.loading()) {
    loadOrders();
  }

  Future<void> loadOrders() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.getOrders();
      final orders = (response['orders'] as List?)
          ?.map((o) => Map<String, dynamic>.from(o))
          .toList() ?? [];
      state = AsyncValue.data(orders);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

final historyProvider = StateNotifierProvider<HistoryNotifier, AsyncValue<List<Map<String, dynamic>>>>((ref) {
  final api = ref.watch(apiServiceProvider);
  return HistoryNotifier(api);
});

// ─── History Tab ─────────────────────────────────────────────────

class HistoryTab extends ConsumerWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyState = ref.watch(historyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order History'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: historyState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.error),
                const SizedBox(height: 16),
                const Text('Failed to load orders'),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.read(historyProvider.notifier).loadOrders(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (orders) {
            if (orders.isEmpty) {
              return _EmptyHistoryView();
            }

            return RefreshIndicator(
              onRefresh: () => ref.read(historyProvider.notifier).loadOrders(),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: orders.length,
                itemBuilder: (context, index) => _OrderHistoryTile(
                  order: orders[index],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EmptyHistoryView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Center(
                child: Text('📋', style: TextStyle(fontSize: 36)),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No orders yet',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(
              'Your order history will appear here after your first order.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderHistoryTile extends ConsumerWidget {
  final Map<String, dynamic> order;

  const _OrderHistoryTile({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placedAt = order['placed_at'] != null
        ? DateFormat('MMM d, h:mm a').format(DateTime.parse(order['placed_at']).toLocal())
        : 'Unknown';

    final status = (order['status'] ?? 'unknown') as String;
    final statusColor = status == 'delivered'
        ? AppColors.success
        : status == 'cancelled'
            ? AppColors.error
            : AppColors.warning;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                        order['restaurant_name'] ?? 'Restaurant',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order['item_name'] ?? 'Item',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    status.replaceAll('_', ' ').toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '₹${order['total_price'] ?? 0}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  placedAt,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Spacer(),

                // Rate button (for delivered orders without rating)
                if (status == 'delivered' && order['rating'] == null) ...[    
                  SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        FeedbackSheet.show(
                          context: context,
                          orderId: order['id'],
                          restaurantName: order['restaurant_name'] ?? 'Restaurant',
                          itemName: order['item_name'] ?? 'Item',
                          onSubmit: (orderId, rating) async {
                            final api = ref.read(apiServiceProvider);
                            await api.submitFeedback(orderId, rating);
                            // Refresh history
                            ref.read(historyProvider.notifier).loadOrders();
                          },
                        );
                      },
                      icon: const Icon(Icons.star_outline_rounded, size: 16),
                      label: const Text('Rate', style: TextStyle(fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        visualDensity: VisualDensity.compact,
                        foregroundColor: AppColors.warning,
                        side: const BorderSide(color: AppColors.warning),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],

                // Rating display (for already-rated orders)
                if (order['rating'] != null) ...[    
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, size: 14, color: AppColors.warning),
                        const SizedBox(width: 4),
                        Text(
                          '${order['rating']}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],

                // Re-order button
                SizedBox(
                  height: 36,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      try {
                        final api = ref.read(apiServiceProvider);
                        final result = await api.reorder(order['id']);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Re-ordering: ${result['reorder']['original_prompt']}'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Failed to re-order')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.replay_rounded, size: 16),
                    label: const Text('Reorder', style: TextStyle(fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
