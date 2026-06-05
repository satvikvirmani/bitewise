import { Router } from 'express';
import logger from '../utils/logger.js';

/**
 * User Routes — /api/v1/user/*
 * User profile and preferences management.
 */
export function createUserRouter(prisma, mcpService, authService) {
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
   * GET /user/swiggy-addresses
   * Fetch saved delivery addresses from Swiggy via MCP.
   */
  router.get('/swiggy-addresses', async (req, res) => {
    try {
      // Get the user's latest Swiggy access token (decrypted)
      const accessToken = await authService.getSwiggyToken(req.user.id);
      
      if (!accessToken) {
        return res.status(401).json({ error: 'No valid Swiggy token found' });
      }

      // Call MCP service with the decrypted token
      const addresses = await mcpService.getUserAddresses(accessToken);
      res.json(addresses);
    } catch (error) {
      logger.error('User: Fetch Swiggy addresses failed', { error: error.message });
      res.status(500).json({ error: 'server_error', message: 'Failed to fetch addresses' });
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
