import { Router } from 'express';
import logger from '../utils/logger.js';

/**
 * User Routes — /api/v1/user/*
 * User profile and preferences management.
 */
export function createUserRouter(prisma, authService, mcpService) {
  const router = Router();

  /**
   * GET /user/profile
   * Returns user preferences, addresses, and diet toggle.
   */
  router.get('/profile', async (req, res) => {
    try {
      const user = await prisma.user.findUnique({
        where: { id: req.user.id },
        include: {
          addresses: {
            orderBy: { isDefault: 'desc' },
          },
        },
      });

      if (!user) {
        return res.status(404).json({ error: 'not_found', message: 'User not found' });
      }

      res.json({
        status: 'success',
        profile: {
          id: user.id,
          name: user.name,
          email: user.email,
          dietPref: user.dietPref,
          addresses: user.addresses.map(a => ({
            id: a.id,
            label: a.label,
            fullAddress: a.fullAddress,
            isDefault: a.isDefault,
          })),
        },
      });
    } catch (err) {
      logger.error('User: Get profile failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to get profile' });
    }
  });

  /**
   * PATCH /user/profile
   * Update user preferences (diet, name).
   */
  router.patch('/profile', async (req, res) => {
    try {
      const { name, dietPref } = req.body;

      // Validate dietPref if provided
      if (dietPref && !['veg', 'non_veg', 'both'].includes(dietPref)) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'dietPref must be one of: veg, non_veg, both',
        });
      }

      const updateData = {};
      if (name !== undefined) updateData.name = name;
      if (dietPref !== undefined) updateData.dietPref = dietPref;

      const user = await prisma.user.update({
        where: { id: req.user.id },
        data: updateData,
      });

      res.json({
        status: 'success',
        profile: {
          id: user.id,
          name: user.name,
          email: user.email,
          dietPref: user.dietPref,
        },
      });
    } catch (err) {
      logger.error('User: Update profile failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to update profile' });
    }
  });

  /**
   * GET /user/addresses/sync
   * Fetches delivery addresses from Swiggy MCP (get_addresses tool),
   * replaces all local addresses for this user, and returns the list.
   * Called by Flutter immediately after login.
   */
  router.get('/addresses/sync', async (req, res) => {
    const userId = req.user.id;

    // Helper: return whatever's already in the DB
    const returnLocal = async (source) => {
      const rows = await prisma.address.findMany({
        where: { userId },
        orderBy: { isDefault: 'desc' },
      });
      return res.json({ status: 'success', source, addresses: rows.map(formatAddress) });
    };

    try {
      // 1. Get the user's decrypted Swiggy access token
      const swiggyToken = authService ? await authService.getSwiggyToken(userId) : null;
      if (!swiggyToken) {
        logger.warn('User: No Swiggy token found for address sync', { userId });
        return returnLocal('local');
      }

      // 2. Call Swiggy MCP get_addresses tool
      logger.info('User: Calling Swiggy MCP get_addresses', { userId });
      const swiggyAddresses = await mcpService.getUserAddresses(swiggyToken);

      // Log the raw shape so we can see what Swiggy returns
      logger.info('User: Swiggy get_addresses raw response', {
        userId,
        count: Array.isArray(swiggyAddresses) ? swiggyAddresses.length : 'non-array',
        sample: JSON.stringify(swiggyAddresses?.[0] || swiggyAddresses).slice(0, 300),
      });

      if (!Array.isArray(swiggyAddresses) || swiggyAddresses.length === 0) {
        return returnLocal('swiggy_empty');
      }

      // 3. Normalise each address (Swiggy may vary field names)
      const normalised = swiggyAddresses
        .map((addr, i) => ({
          swiggyAddressId: String(
            addr.id ?? addr.address_id ?? addr.addressId ?? addr._id ?? ''
          ),
          fullAddress: [
            addr.full_address,
            addr.fullAddress,
            addr.address,
            addr.flat_no && addr.society && `${addr.flat_no}, ${addr.society}`,
            addr.flat_no,
          ].find(Boolean) || '',
          label: addr.tag ?? addr.label ?? addr.title ?? addr.type ?? null,
          isDefault: Boolean(addr.is_default ?? addr.isDefault ?? (i === 0)),
          lat: addr.lat ?? addr.latitude ?? null,
          lng: addr.lng ?? addr.longitude ?? null,
        }))
        .filter(a => a.fullAddress); // drop entries with no usable address text

      if (normalised.length === 0) {
        return returnLocal('swiggy_normalise_empty');
      }

      // 4. Replace all addresses for this user atomically
      await prisma.$transaction([
        prisma.address.deleteMany({ where: { userId } }),
        prisma.address.createMany({
          data: normalised.map(a => ({ ...a, userId })),
          skipDuplicates: true,
        }),
      ]);

      // 5. Return the fresh list
      const fresh = await prisma.address.findMany({
        where: { userId },
        orderBy: { isDefault: 'desc' },
      });

      logger.info('User: Address sync complete', { userId, count: fresh.length });

      res.json({
        status: 'success',
        source: 'swiggy',
        addresses: fresh.map(formatAddress),
      });
    } catch (err) {
      logger.error('User: Address sync failed', { error: err.message, stack: err.stack });
      return returnLocal('error_fallback');
    }
  });



  /**
   * POST /user/addresses
   * Add a new delivery address.
   */
  router.post('/addresses', async (req, res) => {
    try {
      const { label, fullAddress, lat, lng, isDefault } = req.body;

      if (!fullAddress) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'fullAddress is required',
        });
      }

      // If setting as default, unset other defaults
      if (isDefault) {
        await prisma.address.updateMany({
          where: { userId: req.user.id, isDefault: true },
          data: { isDefault: false },
        });
      }

      const address = await prisma.address.create({
        data: {
          userId: req.user.id,
          label: label || null,
          fullAddress,
          lat: lat || null,
          lng: lng || null,
          isDefault: isDefault || false,
        },
      });

      res.status(201).json({
        status: 'success',
        address: {
          id: address.id,
          label: address.label,
          fullAddress: address.fullAddress,
          isDefault: address.isDefault,
        },
      });
    } catch (err) {
      logger.error('User: Add address failed', { error: err.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to add address' });
    }
  });

  return router;
}

// ─── Helpers ─────────────────────────────────────────────────────────

/** Serialise a DB address row into the API response shape. */
function formatAddress(a) {
  return {
    id: a.id,
    label: a.label,
    fullAddress: a.fullAddress,
    isDefault: a.isDefault,
    lat: a.lat ? Number(a.lat) : null,
    lng: a.lng ? Number(a.lng) : null,
  };
}
