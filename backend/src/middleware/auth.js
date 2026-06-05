import logger from '../utils/logger.js';

/**
 * JWT Authentication Middleware.
 * Verifies the JWT from the Authorization header and attaches user info to req.user.
 */
export function authMiddleware(authService) {
  return async (req, res, next) => {
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        error: 'unauthorized',
        message: 'Missing or invalid Authorization header. Expected: Bearer <token>',
      });
    }

    const token = authHeader.slice(7); // Remove 'Bearer '
    const payload = authService.verifyJwt(token);

    if (!payload) {
      return res.status(401).json({
        error: 'unauthorized',
        message: 'Invalid or expired session token. Please log in again.',
      });
    }

    // Attach user info to request
    req.user = {
      id: payload.userId,
      token, // Keep reference for logout
    };

    next();
  };
}

/**
 * Optional auth middleware — does not reject unauthenticated requests,
 * but attaches user info if a valid token is present.
 */
export function optionalAuthMiddleware(authService) {
  return async (req, res, next) => {
    const authHeader = req.headers.authorization;

    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.slice(7);
      const payload = authService.verifyJwt(token);
      if (payload) {
        req.user = { id: payload.userId, token };
      }
    }

    next();
  };
}
