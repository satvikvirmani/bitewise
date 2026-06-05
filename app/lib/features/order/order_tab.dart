import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../features/auth/auth_provider.dart';
import '../../shared/services/api_service.dart';
import 'package:shimmer/shimmer.dart';

// ─── Order State ──────────────────────────────────────────────────

enum OrderTabStatus { idle, loading, results, clarification, error }

class OrderTabState {
  final OrderTabStatus status;
  final String? sessionId;
  final Map<String, dynamic>? parsedIntent;
  final List<Map<String, dynamic>> results;
  final String? message;
  final String? clarificationMessage;
  final List<String>? clarificationSuggestions;
  final String? error;

  const OrderTabState({
    this.status = OrderTabStatus.idle,
    this.sessionId,
    this.parsedIntent,
    this.results = const [],
    this.message,
    this.clarificationMessage,
    this.clarificationSuggestions,
    this.error,
  });
}

// ─── Order Provider ──────────────────────────────────────────────

class OrderNotifier extends StateNotifier<OrderTabState> {
  final ApiService _api;

  OrderNotifier(this._api) : super(const OrderTabState());

  Future<void> submitPrompt(String prompt) async {
    state = const OrderTabState(status: OrderTabStatus.loading);

    try {
      final response = await _api.submitPrompt(prompt);

      if (response['status'] == 'clarification_needed') {
        state = OrderTabState(
          status: OrderTabStatus.clarification,
          sessionId: response['session_id'],
          clarificationMessage: response['message'],
          clarificationSuggestions: (response['suggestions'] as List?)
              ?.map((s) => s.toString())
              .toList(),
        );
      } else {
        final results = (response['results'] as List?)
            ?.map((r) => Map<String, dynamic>.from(r))
            .toList() ?? [];

        state = OrderTabState(
          status: OrderTabStatus.results,
          sessionId: response['session_id'],
          parsedIntent: response['parsed_intent'],
          results: results,
          message: response['message'],
        );
      }
    } catch (e) {
      state = OrderTabState(
        status: OrderTabStatus.error,
        error: 'Failed to process your request. Please try again.',
      );
    }
  }

  Future<void> submitClarification(String response) async {
    if (state.sessionId == null) return;

    state = OrderTabState(
      status: OrderTabStatus.loading,
      sessionId: state.sessionId,
    );

    try {
      final result = await _api.submitClarification(
        sessionId: state.sessionId!,
        response: response,
      );

      final results = (result['results'] as List?)
          ?.map((r) => Map<String, dynamic>.from(r))
          .toList() ?? [];

      state = OrderTabState(
        status: OrderTabStatus.results,
        sessionId: result['session_id'],
        parsedIntent: result['parsed_intent'],
        results: results,
        message: result['message'],
      );
    } catch (e) {
      state = OrderTabState(
        status: OrderTabStatus.error,
        error: 'Failed to process clarification.',
      );
    }
  }

  void reset() {
    state = const OrderTabState();
  }
}

final orderProvider = StateNotifierProvider<OrderNotifier, OrderTabState>((ref) {
  final api = ref.watch(apiServiceProvider);
  return OrderNotifier(api);
});

// ─── Order Tab ───────────────────────────────────────────────────

class OrderTab extends ConsumerStatefulWidget {
  const OrderTab({super.key});

  @override
  ConsumerState<OrderTab> createState() => _OrderTabState();
}

class _OrderTabState extends ConsumerState<OrderTab> {
  final _promptController = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _promptController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    HapticFeedback.lightImpact();
    _focusNode.unfocus();
    ref.read(orderProvider.notifier).submitPrompt(prompt);
  }

  @override
  Widget build(BuildContext context) {
    final orderState = ref.watch(orderProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('BiteWise'),
        centerTitle: false,
        actions: [
          if (orderState.status != OrderTabStatus.idle)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'New search',
              onPressed: () {
                ref.read(orderProvider.notifier).reset();
                _promptController.clear();
              },
            ),
        ],
      ),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Content Area ─────────────────────────────────
            Expanded(
              child: _buildContent(orderState),
            ),

            // ─── Intent Chips ─────────────────────────────────
            if (orderState.parsedIntent != null)
              _IntentChipsRow(intent: orderState.parsedIntent!),

            // ─── Prompt Input Bar ─────────────────────────────
            _PromptInputBar(
              controller: _promptController,
              focusNode: _focusNode,
              onSubmit: _submit,
              isLoading: orderState.status == OrderTabStatus.loading,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(OrderTabState state) {
    switch (state.status) {
      case OrderTabStatus.idle:
        return _IdleView();
      case OrderTabStatus.loading:
        return const _LoadingView();
      case OrderTabStatus.results:
        return _ResultsView(
          results: state.results,
          message: state.message,
          sessionId: state.sessionId,
        );
      case OrderTabStatus.clarification:
        return _ClarificationView(
          message: state.clarificationMessage ?? '',
          suggestions: state.clarificationSuggestions ?? [],
          onRespond: (r) => ref.read(orderProvider.notifier).submitClarification(r),
        );
      case OrderTabStatus.error:
        return _ErrorView(
          error: state.error ?? 'Something went wrong',
          onRetry: () => ref.read(orderProvider.notifier).reset(),
        );
    }
  }
}

// ─── Prompt Input Bar ────────────────────────────────────────────

class _PromptInputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final bool isLoading;

  const _PromptInputBar({
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                hintText: 'What are you craving? 🍕',
                filled: true,
                fillColor: Colors.grey.shade100,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: AppColors.primary, width: 2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Send button — min 48px touch target
          SizedBox(
            width: 48,
            height: 48,
            child: Semantics(
              label: 'Send food request',
              button: true,
              child: Material(
                color: isLoading ? Colors.grey.shade300 : AppColors.primary,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: isLoading ? null : onSubmit,
                  child: Icon(
                    isLoading ? Icons.hourglass_top_rounded : Icons.send_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Intent Chips Row ────────────────────────────────────────────

class _IntentChipsRow extends StatelessWidget {
  final Map<String, dynamic> intent;

  const _IntentChipsRow({required this.intent});

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    if (intent['query'] != null) {
      chips.add(_Chip(label: '🔍 ${intent['query']}'));
    }
    if (intent['max_price'] != null) {
      chips.add(_Chip(label: '₹${intent['max_price']} max'));
    }
    if (intent['min_rating'] != null) {
      chips.add(_Chip(label: '★ ${intent['min_rating']}+'));
    }
    if (intent['max_eta_minutes'] != null) {
      chips.add(_Chip(label: '⏱ ${intent['max_eta_minutes']}min'));
    }
    if (intent['diet'] != null && intent['diet'] != 'both') {
      chips.add(_Chip(label: intent['diet'] == 'veg' ? '🥬 Veg' : '🍗 Non-Veg'));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Container(
      height: 42,
      padding: const EdgeInsets.only(bottom: 4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: chips.map((c) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: c,
        )).toList(),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 13)),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
  }
}

// ─── Idle View ───────────────────────────────────────────────────

class _IdleView extends StatelessWidget {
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
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Center(
                child: Text('🍽️', style: TextStyle(fontSize: 40)),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'What are you craving?',
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Tell me what you want to eat and I\'ll find the best options for you.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            // Example prompts
            _ExamplePrompt(text: '"Biryani under ₹300, rating 4+"'),
            const SizedBox(height: 8),
            _ExamplePrompt(text: '"Veg pizza, fast delivery"'),
            const SizedBox(height: 8),
            _ExamplePrompt(text: '"Butter chicken under ₹350"'),
          ],
        ),
      ),
    );
  }
}

class _ExamplePrompt extends StatelessWidget {
  final String text;
  const _ExamplePrompt({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

// ─── Loading View ────────────────────────────────────────────────

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Animated thinking indicator
          const _ThinkingDots(),
          const SizedBox(height: 20),
          Text(
            'BiteWise is thinking...',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Finding the best options for you',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 40),

          // Skeleton cards
          ...List.generate(3, (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Shimmer.fromColors(
              baseColor: Colors.grey.shade200,
              highlightColor: Colors.grey.shade100,
              child: Container(
                height: 120,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          )),
        ],
      ),
    );
  }
}

class _ThinkingDots extends StatefulWidget {
  const _ThinkingDots();

  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots>
    with TickerProviderStateMixin {
  late List<AnimationController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(3, (i) {
      return AnimationController(
        duration: const Duration(milliseconds: 600),
        vsync: this,
      )..repeat(reverse: true);
    });

    // Stagger the animations
    for (var i = 0; i < _controllers.length; i++) {
      Future.delayed(Duration(milliseconds: i * 200), () {
        if (mounted) _controllers[i].repeat(reverse: true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: _controllers.map((controller) {
        return AnimatedBuilder(
          animation: controller,
          builder: (context, child) {
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 12,
              height: 12 + (controller.value * 12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.4 + controller.value * 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
            );
          },
        );
      }).toList(),
    );
  }
}

// ─── Results View ────────────────────────────────────────────────

class _ResultsView extends StatelessWidget {
  final List<Map<String, dynamic>> results;
  final String? message;
  final String? sessionId;

  const _ResultsView({
    required this.results,
    this.message,
    this.sessionId,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text(
              message!,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: results.length,
            itemBuilder: (context, index) {
              return _RestaurantCard(
                data: results[index],
                sessionId: sessionId,
              );
            },
          ),
        ),
      ],
    );
  }
}

// ─── Restaurant Card ─────────────────────────────────────────────

class _RestaurantCard extends ConsumerWidget {
  final Map<String, dynamic> data;
  final String? sessionId;

  const _RestaurantCard({required this.data, this.sessionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchScore = (data['match_score'] ?? 0) as num;
    final rating = (data['rating'] ?? 0.0) as num;
    final price = (data['price'] ?? 0) as num;
    final effectivePrice = (data['effective_price'] ?? price) as num;
    final eta = (data['eta_minutes'] ?? 0) as num;
    final hasOffer = data['offer'] != null;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Match Score Badge
                _MatchScoreBadge(score: matchScore.toInt()),
                const SizedBox(width: 14),

                // Restaurant Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['name'] ?? 'Restaurant',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        data['item'] ?? 'Item',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Stats row
            Row(
              children: [
                // Rating
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, size: 16, color: AppColors.success),
                      const SizedBox(width: 4),
                      Text(
                        rating.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Price
                if (hasOffer) ...[
                  Text(
                    '₹${price.toInt()}',
                    style: const TextStyle(
                      fontSize: 13,
                      decoration: TextDecoration.lineThrough,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '₹${effectivePrice.toInt()}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: hasOffer ? AppColors.success : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),

                // ETA
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule_rounded, size: 15, color: AppColors.textTertiary),
                    const SizedBox(width: 4),
                    Text(
                      '${eta.toInt()} min',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Offer badge
            if (hasOffer) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.local_offer_rounded, size: 14, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      data['offer'],
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // AI reason
            if (data['ai_reason'] != null) ...[
              const SizedBox(height: 10),
              Text(
                '✨ ${data['ai_reason']}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: AppColors.textSecondary,
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Order button — min 48px height
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  _showConfirmSheet(context, ref);
                },
                child: const Text('Order This'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showConfirmSheet(BuildContext context, WidgetRef ref) {
    final price = (data['effective_price'] ?? data['price'] ?? 0) as num;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirm Order',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),

            // Item
            _ConfirmRow(label: 'Item', value: data['item'] ?? 'Item'),
            _ConfirmRow(label: 'Restaurant', value: data['name'] ?? 'Restaurant'),
            _ConfirmRow(label: 'Delivery', value: '${data['eta_minutes']} min'),
            const Divider(height: 24),
            _ConfirmRow(
              label: 'Total',
              value: '₹${price.toInt()}',
              isBold: true,
            ),

            const SizedBox(height: 24),

            // Confirm button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () async {
                  HapticFeedback.heavyImpact();
                  Navigator.pop(ctx);

                  try {
                    final api = ref.read(apiServiceProvider);
                    await api.confirmOrder(
                      sessionId: sessionId ?? '',
                      restaurantId: data['restaurant_id'] ?? '',
                    );

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('🎉 Order placed successfully!'),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Failed to place order. Try again.'),
                          action: SnackBarAction(
                            label: 'Retry',
                            onPressed: () => _showConfirmSheet(context, ref),
                          ),
                        ),
                      );
                    }
                  }
                },
                child: const Text('Confirm Order'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;

  const _ConfirmRow({
    required this.label,
    required this.value,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              fontSize: isBold ? 18 : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Match Score Badge ───────────────────────────────────────────

class _MatchScoreBadge extends StatelessWidget {
  final int score;

  const _MatchScoreBadge({required this.score});

  Color get _color {
    if (score >= 80) return AppColors.matchScoreHigh;
    if (score >= 60) return AppColors.matchScoreMid;
    return AppColors.matchScoreLow;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$score',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _color,
              height: 1,
            ),
          ),
          Text(
            'match',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w500,
              color: _color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Clarification View ──────────────────────────────────────────

class _ClarificationView extends StatelessWidget {
  final String message;
  final List<String> suggestions;
  final ValueChanged<String> onRespond;

  const _ClarificationView({
    required this.message,
    required this.suggestions,
    required this.onRespond,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.help_outline_rounded, size: 48, color: AppColors.primary),
            const SizedBox(height: 20),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 24),
            ...suggestions.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () => onRespond(s),
                  child: Text(s),
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

// ─── Error View ──────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 56, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              error,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try Again'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
