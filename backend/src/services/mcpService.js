import logger from '../utils/logger.js';

/**
 * MCP Service — interface to Swiggy Food MCP server.
 * Currently STUBBED with realistic hardcoded responses.
 * When the real MCP server is available, replace the stubbed methods.
 */
export class McpService {
  constructor() {
    this.mcpUrl = process.env.SWIGGY_MCP_SERVER_URL;
    this.isStubbed = !this.mcpUrl;

    if (this.isStubbed) {
      logger.info('MCP: Running in stubbed mode (no SWIGGY_MCP_SERVER_URL)');
    } else {
      logger.info('MCP: Connecting to Swiggy MCP server', { url: this.mcpUrl });
    }
  }

  /**
   * Helper to execute a tool on the Swiggy MCP server via HTTP JSON-RPC.
   */
  async _callMcpTool(toolName, args, accessToken) {
    if (!this.mcpUrl) {
      throw new Error('MCP: SWIGGY_MCP_SERVER_URL is not configured');
    }
    if (!accessToken) {
      throw new Error('MCP: accessToken is required for actual MCP calls');
    }

    const payload = {
      jsonrpc: '2.0',
      id: Date.now(),
      method: 'tools/call',
      params: {
        name: toolName,
        arguments: args,
      },
    };

    logger.info(`MCP: Calling tool \${toolName}`);

    const response = await fetch(this.mcpUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer \${accessToken}`,
      },
      body: JSON.stringify(payload),
    });

    if (!response.ok) {
      const errorText = await response.text();
      logger.error('MCP: Server error', { status: response.status, body: errorText });
      throw new Error(`MCP Server Error: \${response.status} - \${errorText}`);
    }

    const data = await response.json();
    if (data.error) {
      logger.error('MCP: RPC error', data.error);
      throw new Error(`MCP RPC Error: \${data.error.message}`);
    }

    // Extract text from standard MCP result
    const textContent = data.result?.content?.find(c => c.type === 'text')?.text;
    if (!textContent) {
      throw new Error('MCP: Invalid response format, no text content');
    }

    return JSON.parse(textContent);
  }

  /**
   * Search restaurants by query and location.
   * Returns an array of restaurant results.
   */
  async searchRestaurants(query, location, filters = {}) {
    if (this.isStubbed) {
      return this._stubbedSearch(query, filters);
    }

    // TODO: Real MCP implementation
    // const result = await this.callTool('search_restaurants', { query, location, ...filters });
    // return result;
  }

  /**
   * Get a restaurant's menu.
   */
  async getRestaurantMenu(restaurantId) {
    if (this.isStubbed) {
      return this._stubbedMenu(restaurantId);
    }

    // TODO: Real MCP implementation
  }

  /**
   * Get active offers for restaurants.
   */
  async getOffers(restaurantIds) {
    if (this.isStubbed) {
      return this._stubbedOffers(restaurantIds);
    }

    // TODO: Real MCP implementation
  }

  /**
   * Place an order via Swiggy.
   */
  async placeOrder(restaurantId, itemId, address, paymentMethod) {
    if (this.isStubbed) {
      return this._stubbedPlaceOrder(restaurantId, itemId);
    }

    // TODO: Real MCP implementation
  }

  /**
   * Get order status.
   */
  async getOrderStatus(orderId) {
    if (this.isStubbed) {
      return this._stubbedOrderStatus(orderId);
    }

    // TODO: Real MCP implementation
  }

  /**
   * Get user's saved addresses from Swiggy.
   */
  async getUserAddresses(accessToken) {
    if (this.isStubbed) {
      return this._stubbedAddresses();
    }

    try {
      // Call actual Swiggy MCP Server
      const result = await this._callMcpTool('get_addresses', {}, accessToken);
      // Ensure we map the MCP response to our schema if necessary
      // Assuming Swiggy MCP returns a structure that we can map or use directly
      return result;
    } catch (err) {
      logger.warn('MCP: Real implementation for getUserAddresses failed. Falling back to stub.', { error: err.message });
      return this._stubbedAddresses();
    }
  }

  // ─── Stubbed Responses ─────────────────────────────────────────────

  _stubbedSearch(query, filters) {
    const lowerQuery = query.toLowerCase();

    // Generate realistic restaurant data based on the query
    const restaurants = [
      {
        restaurant_id: 'swiggy_rst_001',
        name: 'Paradise Biryani House',
        cuisine: ['Biryani', 'Hyderabadi', 'North Indian'],
        rating: 4.5,
        reviews: 3241,
        item: `${this._capitalize(query)}`,
        price: 299,
        effective_price: 239,
        offer: '20% off up to ₹80',
        eta_minutes: 35,
        image_url: null,
      },
      {
        restaurant_id: 'swiggy_rst_002',
        name: 'Spice Kitchen',
        cuisine: ['North Indian', 'Chinese', 'Mughlai'],
        rating: 4.3,
        reviews: 1876,
        item: `${this._capitalize(query)} Special`,
        price: 249,
        effective_price: 249,
        offer: null,
        eta_minutes: 28,
        image_url: null,
      },
      {
        restaurant_id: 'swiggy_rst_003',
        name: 'Royal Flavors',
        cuisine: ['North Indian', 'Biryani'],
        rating: 4.1,
        reviews: 952,
        item: `Classic ${this._capitalize(query)}`,
        price: 199,
        effective_price: 179,
        offer: '10% off',
        eta_minutes: 42,
        image_url: null,
      },
      {
        restaurant_id: 'swiggy_rst_004',
        name: 'The Great Indian Kitchen',
        cuisine: ['Indian', 'Street Food'],
        rating: 4.6,
        reviews: 4102,
        item: `Premium ${this._capitalize(query)}`,
        price: 399,
        effective_price: 339,
        offer: '15% off up to ₹60',
        eta_minutes: 25,
        image_url: null,
      },
      {
        restaurant_id: 'swiggy_rst_005',
        name: 'Budget Bites',
        cuisine: ['Indian', 'Fast Food'],
        rating: 3.9,
        reviews: 687,
        item: `${this._capitalize(query)} Combo`,
        price: 159,
        effective_price: 159,
        offer: null,
        eta_minutes: 20,
        image_url: null,
      },
    ];

    // Apply filters
    let filtered = restaurants;

    if (filters.maxPrice) {
      filtered = filtered.filter(r => r.effective_price <= filters.maxPrice);
    }
    if (filters.minRating) {
      filtered = filtered.filter(r => r.rating >= filters.minRating);
    }
    if (filters.maxEta) {
      filtered = filtered.filter(r => r.eta_minutes <= filters.maxEta);
    }
    if (filters.diet === 'veg') {
      // In stubbed mode, all items are available in veg
      filtered = filtered.map(r => ({ ...r, item: `Veg ${r.item}` }));
    }

    logger.info('MCP (stubbed): Search results', { query, count: filtered.length });
    return filtered;
  }

  _stubbedMenu(restaurantId) {
    return {
      restaurant_id: restaurantId,
      items: [
        { id: 'item_001', name: 'Signature Biryani', price: 299, available: true },
        { id: 'item_002', name: 'Butter Chicken', price: 349, available: true },
        { id: 'item_003', name: 'Paneer Tikka', price: 249, available: true },
        { id: 'item_004', name: 'Dal Makhani', price: 199, available: true },
        { id: 'item_005', name: 'Naan (2 pcs)', price: 79, available: true },
      ],
    };
  }

  _stubbedOffers(restaurantIds) {
    return restaurantIds.map(id => ({
      restaurant_id: id,
      offers: [
        { code: 'BITE20', discount: '20% off up to ₹80', min_order: 199 },
      ],
    }));
  }

  _stubbedPlaceOrder(restaurantId, itemId) {
    const orderId = `SWG${new Date().toISOString().replace(/[-:T.Z]/g, '').slice(0, 14)}${Math.random().toString(36).slice(2, 7).toUpperCase()}`;

    return {
      success: true,
      order_id: orderId,
      restaurant_id: restaurantId,
      item_id: itemId,
      status: 'confirmed',
      eta_minutes: 35,
      message: 'Order placed successfully!',
    };
  }

  _stubbedOrderStatus(orderId) {
    // Simulate order progression based on time
    const stages = ['confirmed', 'preparing', 'picked_up', 'on_the_way', 'delivered'];
    const randomStage = stages[Math.floor(Math.random() * 4)]; // Don't auto-deliver

    return {
      order_id: orderId,
      status: randomStage,
      eta_minutes: randomStage === 'on_the_way' ? 10 : 25,
      updated_at: new Date().toISOString(),
    };
  }

  _stubbedAddresses() {
    return [
      { id: 'addr_001', label: 'Home', full_address: '123 MG Road, Bangalore, 560001', is_default: true },
      { id: 'addr_002', label: 'Work', full_address: '456 Electronic City, Bangalore, 560100', is_default: false },
    ];
  }

  _capitalize(str) {
    return str.split(' ').map(w => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase()).join(' ');
  }
}
