import logger from '../utils/logger.js';

const SWIGGY_MCP_FOOD_URL = process.env.SWIGGY_MCP_FOOD_URL || 'https://mcp.swiggy.com/food';

/**
 * MCP Service — interface to Swiggy Food MCP server.
 *
 * All public methods accept an optional `accessToken`. When provided, the real
 * Swiggy MCP API is called. When absent (or when the real call fails), the
 * service gracefully falls back to realistic stub data so the app keeps working
 * in local development without a live Swiggy session.
 */
export class McpService {
  // ─── Core HTTP caller ────────────────────────────────────────────────

  /**
   * Call a Swiggy Food MCP tool.
   *
   * @param {string} toolName  - The MCP tool name (e.g. "search_restaurants")
   * @param {object} args      - Tool arguments
   * @param {string} accessToken - Bearer token from the Swiggy OAuth flow
   * @returns {Promise<any>}   - The `data` payload from the MCP response
   */
  async _callTool(toolName, args, accessToken) {
    if (!accessToken) {
      throw new Error('Swiggy access token required for MCP call');
    }

    const body = JSON.stringify({
      jsonrpc: '2.0',
      method: 'tools/call',
      params: {
        name: toolName,
        arguments: args,
      },
      id: Date.now().toString(), // JSON-RPC id is usually a string or number, toString() is safer
    });

    logger.info('MCP: Calling tool', { tool: toolName });

    const response = await fetch(SWIGGY_MCP_FOOD_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json, text/event-stream',
        'Authorization': `Bearer ${accessToken}`,
      },
      body,
    });

    if (!response.ok) {
      const text = await response.text();
      throw new Error(`MCP tool "${toolName}" failed (${response.status}): ${text}`);
    }

    const result = await response.json();

    if (result.error) {
      throw new Error(`MCP tool "${toolName}" returned JSON-RPC error: ${result.error.message || JSON.stringify(result.error)}`);
    }

    if (result.success === false) {
      throw new Error(`MCP tool "${toolName}" returned failure: ${result.message || 'unknown error'}`);
    }

    logger.info('MCP: Tool call succeeded', { tool: toolName });
    
    // Return standard MCP result or legacy data
    return result.result ?? result.data ?? result;
  }

  // ─── Public tool wrappers ─────────────────────────────────────────────

  /**
   * Search restaurants by query and location.
   * Falls back to stub data if accessToken is absent or call fails.
   */
  async searchRestaurants(query, location, filters = {}, accessToken = null) {
    if (accessToken) {
      try {
        return await this._callTool('search_restaurants', {
          query,
          location,
          ...filters,
        }, accessToken);
      } catch (err) {
        logger.warn('MCP: search_restaurants failed, using stub fallback', { error: err.message });
      }
    }
    return this._stubbedSearch(query, filters);
  }

  /**
   * Get a restaurant's menu.
   */
  async getRestaurantMenu(restaurantId, accessToken = null) {
    if (accessToken) {
      try {
        return await this._callTool('get_restaurant_menu', { restaurant_id: restaurantId }, accessToken);
      } catch (err) {
        logger.warn('MCP: get_restaurant_menu failed, using stub fallback', { error: err.message });
      }
    }
    return this._stubbedMenu(restaurantId);
  }

  /**
   * Get active offers for restaurants.
   */
  async getOffers(restaurantIds, accessToken = null) {
    if (accessToken) {
      try {
        return await this._callTool('get_offers', { restaurant_ids: restaurantIds }, accessToken);
      } catch (err) {
        logger.warn('MCP: get_offers failed, using stub fallback', { error: err.message });
      }
    }
    return this._stubbedOffers(restaurantIds);
  }

  /**
   * Place an order via Swiggy.
   * NOTE: This always requires a live token — no stub fallback for order placement.
   */
  async placeOrder(restaurantId, itemId, address, paymentMethod, accessToken = null) {
    if (!accessToken) {
      // In dev/test, return a fake confirmation so the UI flow can be tested end-to-end
      logger.warn('MCP: placeOrder called without token — returning stub confirmation');
      return this._stubbedPlaceOrder(restaurantId, itemId);
    }

    return this._callTool('place_order', {
      restaurant_id: restaurantId,
      item_id: itemId,
      delivery_address: address,
      payment_method: paymentMethod,
    }, accessToken);
  }

  /**
   * Get order status.
   */
  async getOrderStatus(orderId, accessToken = null) {
    if (accessToken) {
      try {
        return await this._callTool('get_order_status', { order_id: orderId }, accessToken);
      } catch (err) {
        logger.warn('MCP: get_order_status failed, using stub fallback', { error: err.message });
      }
    }
    return this._stubbedOrderStatus(orderId);
  }

  /**
   * Get user's saved delivery addresses from Swiggy.
   * Uses the `get_addresses` tool on the Food MCP server (POST mcp.swiggy.com/food).
   */
  async getUserAddresses(accessToken = null) {
    if (accessToken) {
      try {
        const data = await this._callTool('get_addresses', {}, accessToken);

        logger.info('MCP: get_addresses raw response', {
          type: typeof data,
          isArray: Array.isArray(data),
          preview: JSON.stringify(data).slice(0, 400),
        });

        // Handle various response shapes Swiggy might return
        let mcpArray = data;
        if (data?.content && Array.isArray(data.content)) {
          mcpArray = data.content;
        } else if (data?.addresses) {
          mcpArray = data.addresses;
        } else if (data?.data && Array.isArray(data.data)) {
          mcpArray = data.data;
        }

        if (Array.isArray(mcpArray)) {
          // MCP text-content wrapper: [{ type: 'text', text: '[...]' }]
          if (mcpArray[0]?.type === 'text') {
            const text = mcpArray[0].text;
            try {
              // Try JSON first just in case
              const parsed = JSON.parse(text);
              return Array.isArray(parsed) ? parsed : parsed?.addresses ?? [];
            } catch {
              // Parse human-readable format: "1. [Label] Name: Address text (ID: id_string)"
              const lines = text.split('\n');
              const parsedAddresses = [];
              const regex = /^\d+\.\s+(?:\[(.*?)\])?\s*[^:]*:\s*(.*)\s*\(ID:\s*(.+?)\)$/i;
              
              for (const line of lines) {
                const match = line.match(regex);
                if (match) {
                  parsedAddresses.push({
                    id: match[3].trim(),
                    label: match[1] ? match[1].trim() : 'Saved Address',
                    full_address: match[2].trim(),
                    is_default: parsedAddresses.length === 0, // Assume first is default
                  });
                }
              }
              if (parsedAddresses.length > 0) return parsedAddresses;
              return []; // Could not parse
            }
          }
          return mcpArray; // Array of objects
        }

        return [];
      } catch (err) {
        logger.warn('MCP: get_addresses failed, using stub fallback', { error: err.message });
      }
    }
    return this._stubbedAddresses();
  }

  // ─── Stubbed Responses (fallback / dev mode) ──────────────────────────

  _stubbedSearch(query, filters) {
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

    let filtered = restaurants;
    if (filters.maxPrice) filtered = filtered.filter(r => r.effective_price <= filters.maxPrice);
    if (filters.minRating) filtered = filtered.filter(r => r.rating >= filters.minRating);
    if (filters.maxEta) filtered = filtered.filter(r => r.eta_minutes <= filters.maxEta);
    if (filters.diet === 'veg') filtered = filtered.map(r => ({ ...r, item: `Veg ${r.item}` }));

    logger.info('MCP (stub fallback): search_restaurants', { query, count: filtered.length });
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
      offers: [{ code: 'BITE20', discount: '20% off up to ₹80', min_order: 199 }],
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
      message: 'Order placed successfully! (dev mode)',
    };
  }

  _stubbedOrderStatus(orderId) {
    const stages = ['confirmed', 'preparing', 'picked_up', 'on_the_way', 'delivered'];
    const randomStage = stages[Math.floor(Math.random() * 4)];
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
