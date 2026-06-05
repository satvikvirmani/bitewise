import { Router } from 'express';
import logger from '../utils/logger.js';

/**
 * Auth Routes — /api/v1/auth/*
 * Handles Swiggy OAuth 2.1 + PKCE flow and BiteWise JWT session management.
 *
 * OAuth redirect flow (works on all platforms — web, iOS, Android):
 *
 *   1. Flutter → GET /auth/login
 *              ← { url, state }
 *
 *   2. Flutter opens `url` in browser tab/window
 *      User logs in to Swiggy
 *
 *   3. Swiggy → GET /auth/callback?code=...&state=...  (our redirect_uri)
 *      Backend completes PKCE token exchange → stores JWT in memory by state
 *      Backend responds with HTML success page (browser-facing)
 *
 *   4. Flutter polls GET /auth/poll/:state every 1.5s
 *              ← { status: 'complete', jwt, user }  (once ready)
 *
 * This polling approach works on all platforms:
 *   - Web/Chrome: no deep links needed
 *   - iOS/Android: same polling, browser can be closed by user or deep-link
 */
export function createAuthRouter(authService) {
  const router = Router();

  // ─── GET /login ───────────────────────────────────────────────────────
  /**
   * Initiates the Swiggy OAuth flow. Returns the authorization URL + state.
   * The Flutter app opens this URL in a browser tab / system browser.
   */
  router.get('/login', async (req, res) => {
    try {
      const { url, state } = await authService.getAuthorizationUrl();
      logger.info('Auth: Login initiated', { state });
      res.json({ url, state });
    } catch (err) {
      logger.error('Auth: Login failed', { error: err.message });
      res.status(500).json({ error: 'login_failed', message: 'Failed to initiate login' });
    }
  });

  // ─── GET /callback ────────────────────────────────────────────────────
  /**
   * Browser-facing. Swiggy redirects here after user consent.
   * Completes the PKCE token exchange, stores the result for polling,
   * then serves an HTML success page (closes the tab on web, or
   * deep-links back to the mobile app).
   */
  router.get('/callback', async (req, res) => {
    const { code, state, error, error_description } = req.query;

    if (error) {
      logger.warn('Auth: Swiggy returned OAuth error', { error, error_description });
      authService.storeOAuthResult(state, {
        error,
        message: error_description || 'Login was cancelled or denied',
      });
      return res.send(buildHtmlPage({
        success: false,
        title: 'Login Failed',
        message: error_description || 'Login was cancelled.',
        state,
      }));
    }

    if (!code || !state) {
      logger.warn('Auth: OAuth callback missing code or state');
      return res.status(400).send(buildHtmlPage({
        success: false,
        title: 'Invalid Callback',
        message: 'Missing required OAuth parameters.',
        state,
      }));
    }

    try {
      // Complete the full token exchange + user upsert
      const result = await authService.handleCallback(code, state);

      // Store the JWT + user so Flutter's polling endpoint can return it
      authService.storeOAuthResult(state, { jwt: result.jwt, user: result.user });

      logger.info('Auth: OAuth callback complete — result stored for polling', { state });

      res.send(buildHtmlPage({
        success: true,
        title: 'Login Successful!',
        message: 'You are now logged in. You can close this tab and return to BiteWise.',
        state,
      }));
    } catch (err) {
      logger.error('Auth: Callback token exchange failed', { error: err.message, state });

      authService.storeOAuthResult(state, {
        error: 'token_exchange_failed',
        message: err.message,
      });

      res.status(500).send(buildHtmlPage({
        success: false,
        title: 'Login Failed',
        message: 'Authentication failed. Please try again.',
        state,
      }));
    }
  });

  // ─── GET /poll/:state ─────────────────────────────────────────────────
  /**
   * Flutter polls this every ~1.5s after initiating login.
   * Returns { status: 'pending' } until the callback completes,
   * then { status: 'complete', jwt, user } or { status: 'error', message }.
   * The result is consumed on first successful read (one-shot).
   */
  router.get('/poll/:state', (req, res) => {
    const { state } = req.params;

    if (!state) {
      return res.status(400).json({ error: 'missing_state' });
    }

    const result = authService.consumeOAuthResult(state);

    if (!result) {
      return res.json({ status: 'pending' });
    }

    if (result.error) {
      logger.warn('Auth: Poll returned error', { state, error: result.error });
      return res.json({ status: 'error', message: result.message || result.error });
    }

    logger.info('Auth: Poll returned complete result', { state });
    return res.json({ status: 'complete', jwt: result.jwt, user: result.user });
  });

  // ─── POST /callback ───────────────────────────────────────────────────
  /**
   * Legacy / direct API call. Flutter may call this if it has the code+state
   * from a deep link (mobile only). On web, polling is used instead.
   */
  router.post('/callback', async (req, res) => {
    try {
      const { code, state } = req.body;

      if (!code) {
        return res.status(400).json({ error: 'invalid_request', message: 'Authorization code is required' });
      }
      if (!state) {
        return res.status(400).json({ error: 'invalid_request', message: 'OAuth state parameter is required' });
      }

      const result = await authService.handleCallback(code, state);

      res.json({ status: 'success', jwt: result.jwt, user: result.user });
    } catch (err) {
      logger.error('Auth: Callback failed', { error: err.message });
      const isClientError = err.message.includes('Invalid or expired OAuth state') ||
        err.message.includes('Token exchange failed (4');
      res.status(isClientError ? 400 : 500).json({
        error: isClientError ? 'invalid_state' : 'auth_failed',
        message: err.message,
      });
    }
  });

  // ─── POST /logout ─────────────────────────────────────────────────────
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

  // ─── GET /me ──────────────────────────────────────────────────────────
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

// ─── HTML Success Page ────────────────────────────────────────────────────

/**
 * Builds the browser-facing HTML page shown after OAuth redirect.
 * On web: user sees "Login Successful, close this tab".
 * On mobile: attempts to deep-link back to the app.
 */
function buildHtmlPage({ success, title, message, state }) {
  const icon = success ? '✅' : '❌';
  const color = success ? '#4ade80' : '#f87171';
  const deepLinkUri = state
    ? `bitewise://auth/callback?state=${encodeURIComponent(state)}&success=${success}`
    : null;

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>BiteWise — ${title}</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
      background: linear-gradient(135deg, #0f0f0f 0%, #1a1a2e 100%);
      color: #f0f0f0;
      padding: 24px;
    }
    .card {
      background: rgba(255,255,255,0.05);
      border: 1px solid rgba(255,255,255,0.1);
      border-radius: 20px;
      padding: 48px 40px;
      text-align: center;
      max-width: 400px;
      width: 100%;
      backdrop-filter: blur(12px);
    }
    .icon { font-size: 56px; margin-bottom: 20px; }
    h1 { font-size: 24px; font-weight: 700; color: ${color}; margin-bottom: 12px; }
    p { font-size: 15px; color: #aaa; line-height: 1.6; margin-bottom: 24px; }
    .btn {
      display: inline-block;
      padding: 12px 28px;
      background: ${color};
      color: #000;
      border-radius: 50px;
      font-weight: 600;
      font-size: 14px;
      text-decoration: none;
      cursor: pointer;
    }
    .close-hint { font-size: 13px; color: #666; margin-top: 16px; }
  </style>
</head>
<body>
  <div class="card">
    <div class="icon">${icon}</div>
    <h1>${title}</h1>
    <p>${message}</p>
    ${deepLinkUri ? `<a class="btn" href="${deepLinkUri}">Return to BiteWise</a>` : ''}
    <p class="close-hint">You can close this tab.</p>
  </div>
  <script>
    // If opened as a popup, notify the parent window and close.
    if (window.opener && !window.opener.closed) {
      window.opener.postMessage({ type: 'bitewise_oauth', success: ${success}, state: '${state || ''}' }, '*');
      setTimeout(() => window.close(), 800);
    }
    // On mobile browsers, attempt to deep-link back to the app.
    ${deepLinkUri ? `else { window.location.href = '${deepLinkUri}'; }` : ''}
  </script>
</body>
</html>`;
}
