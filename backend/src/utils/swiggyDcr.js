import logger from './logger.js';

const SWIGGY_DCR_URL = 'https://mcp.swiggy.com/auth/register';

// In-memory cache so we only register once per process lifetime.
let cachedClientId = process.env.SWIGGY_CLIENT_ID || null;

/**
 * Returns the Swiggy OAuth client_id, registering via DCR if we don't have one yet.
 *
 * Dynamic Client Registration (RFC 7591):
 * POST /auth/register
 * No pre-shared secret required — Swiggy issues credentials on the fly.
 */
export async function getClientId() {
  if (cachedClientId) {
    return cachedClientId;
  }

  logger.info('Swiggy DCR: No client_id found — registering new OAuth client');

  const redirectUris = [
    process.env.SWIGGY_REDIRECT_URI || 'http://localhost:3000/auth/callback',
  ];

  const body = {
    client_name: 'BiteWise',
    redirect_uris: redirectUris,
    grant_types: ['authorization_code'],
    response_types: ['code'],
    token_endpoint_auth_method: 'none', // PKCE public client — no client_secret
    scope: 'mcp:tools',
    application_type: 'native',
  };

  const response = await fetch(SWIGGY_DCR_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });

  if (!response.ok) {
    const text = await response.text();
    throw new Error(`Swiggy DCR failed (${response.status}): ${text}`);
  }

  const data = await response.json();

  if (!data.client_id) {
    throw new Error('Swiggy DCR response missing client_id');
  }

  cachedClientId = data.client_id;
  logger.info('Swiggy DCR: Registered successfully', { clientId: cachedClientId });

  // Log a hint so the developer can persist this in their .env
  logger.info(`Swiggy DCR: Add this to your .env to skip re-registration: SWIGGY_CLIENT_ID=${cachedClientId}`);

  return cachedClientId;
}

/**
 * Force-clear the cached client_id (useful in tests or if registration needs retry).
 */
export function clearClientIdCache() {
  cachedClientId = null;
}
