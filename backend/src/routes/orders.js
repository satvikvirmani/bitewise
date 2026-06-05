import { Router } from 'express';
import { v4 as uuidv4 } from 'uuid';
import logger from '../utils/logger.js';

/**
 * Order Routes — /api/v1/orders/*
 * Order placement, status tracking, history, and re-ordering.
 */
export function createOrderRouter(prisma, mcpService) {
  const router = Router();

  /**
   * POST /agent/confirm
   * Confirm a selected restaurant option and place the order.
   * Uses an idempotency key to prevent duplicate orders.
   */
  router.post('/confirm', async (req, res) => {
    try {
      const { session_id, restaurant_id, item_id, idempotency_key } = req.body;

      if (!session_id || !restaurant_id) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'session_id and restaurant_id are required',
        });
      }

      // Check idempotency
      const idemKey = idempotency_key || uuidv4();
      const existingOrder = await prisma.order.findFirst({
        where: {
          agentSessionId: session_id,
          userId: req.user.id,
        },
      });

      if (existingOrder) {
        logger.info('Order: Duplicate order prevented', { orderId: existingOrder.id });
        return res.json({
          status: 'success',
          message: 'Order already placed',
          order: {
            id: existingOrder.id,
            swiggy_order_id: existingOrder.swiggyOrderId,
            status: existingOrder.status,
          },
        });
      }

      // Get session for context
      const session = await prisma.agentSession.findUnique({
        where: { id: session_id },
      });

      if (!session || session.userId !== req.user.id) {
        return res.status(404).json({
          error: 'not_found',
          message: 'Agent session not found',
        });
      }

      // Find the selected restaurant in results
      const results = session.results || [];
      const selected = results.find(r => r.restaurant_id === restaurant_id);

      if (!selected) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'Selected restaurant not found in session results',
        });
      }

      // Get user's default address
      const address = await prisma.address.findFirst({
        where: { userId: req.user.id, isDefault: true },
      });

      // Place order via MCP (stubbed)
      const mcpResult = await mcpService.placeOrder(
        restaurant_id,
        item_id || 'item_001',
        address?.fullAddress || 'Default Address',
        'saved_method'
      );

      if (!mcpResult.success) {
        logger.error('Order: MCP place_order failed', { restaurant_id });
        return res.status(500).json({
          error: 'order_failed',
          message: 'Failed to place order with Swiggy. Please try again.',
        });
      }

      // Create order record
      const order = await prisma.order.create({
        data: {
          userId: req.user.id,
          agentSessionId: session_id,
          swiggyOrderId: mcpResult.order_id,
          restaurantName: selected.name,
          itemName: selected.item,
          totalPrice: selected.effective_price || selected.price,
          status: 'confirmed',
          rawPayload: mcpResult,
        },
      });

      // Update session status
      await prisma.agentSession.update({
        where: { id: session_id },
        data: { status: 'ordered' },
      });

      logger.info('Order: Placed successfully', {
        orderId: order.id,
        swiggyOrderId: mcpResult.order_id,
      });

      res.json({
        status: 'success',
        message: 'Order placed successfully!',
        order: {
          id: order.id,
          swiggy_order_id: mcpResult.order_id,
          restaurant_name: selected.name,
          item_name: selected.item,
          total_price: selected.effective_price || selected.price,
          eta_minutes: mcpResult.eta_minutes,
          status: 'confirmed',
        },
      });
    } catch (err) {
      logger.error('Order: Confirm failed', { error: err.message, stack: err.stack });
      res.status(500).json({
        error: 'order_failed',
        message: 'Failed to place order. Please try again.',
      });
    }
  });

  /**
   * GET /orders
   * List past orders (last 10 for MVP).
   */
  router.get('/', async (req, res) => {
    try {
      const orders = await prisma.order.findMany({
        where: { userId: req.user.id },
        orderBy: { placedAt: 'desc' },
        take: 10,
      });

      res.json({
        status: 'success',
        orders: orders.map(o => ({
          id: o.id,
          swiggy_order_id: o.swiggyOrderId,
          restaurant_name: o.restaurantName,
          item_name: o.itemName,
          total_price: o.totalPrice,
          status: o.status,
          placed_at: o.placedAt,
          delivered_at: o.deliveredAt,
          rating: o.rating,
        })),
      });
    } catch (err) {
      logger.error('Order: List failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to fetch orders' });
    }
  });

  /**
   * GET /orders/:id
   * Get details of a specific order.
   */
  router.get('/:id', async (req, res) => {
    try {
      const order = await prisma.order.findFirst({
        where: { id: req.params.id, userId: req.user.id },
      });

      if (!order) {
        return res.status(404).json({ error: 'not_found', message: 'Order not found' });
      }

      res.json({
        status: 'success',
        order: {
          id: order.id,
          swiggy_order_id: order.swiggyOrderId,
          restaurant_name: order.restaurantName,
          item_name: order.itemName,
          total_price: order.totalPrice,
          status: order.status,
          placed_at: order.placedAt,
          delivered_at: order.deliveredAt,
          rating: order.rating,
        },
      });
    } catch (err) {
      logger.error('Order: Get details failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to fetch order' });
    }
  });

  /**
   * GET /orders/:id/status
   * Get live order status (polled by frontend every 30s).
   */
  router.get('/:id/status', async (req, res) => {
    try {
      const order = await prisma.order.findFirst({
        where: { id: req.params.id, userId: req.user.id },
      });

      if (!order) {
        return res.status(404).json({ error: 'not_found', message: 'Order not found' });
      }

      // Poll MCP for latest status (stubbed)
      const mcpStatus = await mcpService.getOrderStatus(order.swiggyOrderId);

      // Update order status in DB if changed
      if (mcpStatus.status !== order.status) {
        await prisma.order.update({
          where: { id: order.id },
          data: {
            status: mcpStatus.status,
            deliveredAt: mcpStatus.status === 'delivered' ? new Date() : null,
          },
        });
      }

      res.json({
        status: 'success',
        order_status: {
          order_id: order.id,
          swiggy_order_id: order.swiggyOrderId,
          current_status: mcpStatus.status,
          eta_minutes: mcpStatus.eta_minutes,
          updated_at: mcpStatus.updated_at,
          stages: [
            { name: 'confirmed', completed: true },
            { name: 'preparing', completed: ['preparing', 'picked_up', 'on_the_way', 'delivered'].includes(mcpStatus.status) },
            { name: 'picked_up', completed: ['picked_up', 'on_the_way', 'delivered'].includes(mcpStatus.status) },
            { name: 'delivered', completed: mcpStatus.status === 'delivered' },
          ],
        },
      });
    } catch (err) {
      logger.error('Order: Status check failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to fetch order status' });
    }
  });

  /**
   * POST /orders/:id/reorder
   * Re-trigger a previous order (returns the original prompt for the agent).
   */
  router.post('/:id/reorder', async (req, res) => {
    try {
      const order = await prisma.order.findFirst({
        where: { id: req.params.id, userId: req.user.id },
        include: { agentSession: true },
      });

      if (!order) {
        return res.status(404).json({ error: 'not_found', message: 'Order not found' });
      }

      // Return the original prompt for the client to re-submit
      res.json({
        status: 'success',
        reorder: {
          original_prompt: order.agentSession?.prompt || `${order.itemName} from ${order.restaurantName}`,
          restaurant_name: order.restaurantName,
          item_name: order.itemName,
        },
      });
    } catch (err) {
      logger.error('Order: Reorder failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to prepare reorder' });
    }
  });

  /**
   * POST /orders/:id/feedback
   * Submit post-delivery feedback (rating 1-5).
   */
  router.post('/:id/feedback', async (req, res) => {
    try {
      const { rating } = req.body;

      if (!rating || rating < 1 || rating > 5) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'Rating must be between 1 and 5',
        });
      }

      const order = await prisma.order.findFirst({
        where: { id: req.params.id, userId: req.user.id },
      });

      if (!order) {
        return res.status(404).json({ error: 'not_found', message: 'Order not found' });
      }

      await prisma.order.update({
        where: { id: order.id },
        data: { rating },
      });

      res.json({ status: 'success', message: 'Feedback submitted' });
    } catch (err) {
      logger.error('Order: Feedback failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to submit feedback' });
    }
  });

  return router;
}
