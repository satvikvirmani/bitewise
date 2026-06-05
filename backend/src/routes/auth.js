import { Router } from 'express';
import logger from '../utils/logger.js';

/**
 * Auth Routes — /api/v1/auth/*
 * Handles Swiggy OAuth flow (stubbed) and session management.
 */
export function createAuthRouter(authService) {
  const router = Router();

  /**
   * GET /auth/login
   * Initiates the Swiggy OAuth flow. Returns the authorization URL.
   * The Flutter app opens this URL in ASWebAuth (iOS) / Chrome Custom Tab (Android).
   */
  router.get('/login', async (req, res) => {
    try {
      const { url, state, codeVerifier } = await authService.getAuthorizationUrl();
      logger.info('Auth: Login initiated');
      res.json({ url, state, codeVerifier });
    } catch (err) {
      logger.error('Auth: Login failed', { error: err.message });
      res.status(500).json({ error: 'login_failed', message: 'Failed to initiate login' });
    }
  });

  /**
   * POST /auth/callback
   * Handles the OAuth redirect callback. Exchanges the authorization code for tokens.
   * Creates or updates the user and returns a JWT session token.
   */
  router.post('/callback', async (req, res) => {
    try {
      const { code, state, redirect_uri } = req.body;

      if (!code) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'Authorization code is required',
        });
      }
      
      const codeVerifier = authService.pendingVerifiers.get(state);
      if (!codeVerifier) {
        return res.status(400).json({ error: 'invalid_request', message: 'Invalid or expired state' });
      }
      authService.pendingVerifiers.delete(state);

      const result = await authService.handleCallback(code, codeVerifier, redirect_uri);

      res.json({
        status: 'success',
        jwt: result.jwt,
        user: result.user,
      });
    } catch (err) {
      logger.error('Auth: Callback failed', { error: err.message });
      res.status(500).json({ error: 'auth_failed', message: 'Authentication failed' });
    }
  });

  /**
   * POST /auth/logout
   * Clears the current session.
   */
  router.post('/logout', async (req, res) => {
    try {
      const authHeader = req.headers.authorization;
      if (authHeader && authHeader.startsWith('Bearer ')) {
        const token = authHeader.slice(7);
        const payload = authService.verifyJwt(token);
        if (payload) {
          await authService.logout(payload.userId, token);
        }
      }

      res.json({ status: 'success', message: 'Logged out successfully' });
    } catch (err) {
      logger.error('Auth: Logout failed', { error: err.message });
      res.status(500).json({ error: 'logout_failed', message: 'Logout failed' });
    }
  });

  /**
   * GET /auth/me
   * Returns the currently authenticated user's profile.
   * Requires a valid JWT in the Authorization header.
   */
  router.get('/me', async (req, res) => {
    try {
      const authHeader = req.headers.authorization;
      if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({ error: 'unauthorized', message: 'Not authenticated' });
      }

      const token = authHeader.slice(7);
      const payload = authService.verifyJwt(token);
      if (!payload) {
        return res.status(401).json({ error: 'unauthorized', message: 'Invalid or expired token' });
      }

      const profile = await authService.getUserProfile(payload.userId);
      if (!profile) {
        return res.status(404).json({ error: 'not_found', message: 'User not found' });
      }

      res.json({ status: 'success', user: profile });
    } catch (err) {
      logger.error('Auth: Get profile failed', { error: err.message });
      res.status(500).json({ error: 'profile_failed', message: 'Failed to get profile' });
    }
  });

  return router;
}
