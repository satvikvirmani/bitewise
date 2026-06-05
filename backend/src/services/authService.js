import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { v4 as uuidv4 } from 'uuid';
import { encrypt, decrypt } from '../utils/encryption.js';
import { getClientId } from '../utils/swiggyDcr.js';
import logger from '../utils/logger.js';

const JWT_EXPIRY = '7d';
const SWIGGY_MCP_BASE_URL = 'https://mcp.swiggy.com';
const PKCE_TTL_MS = 10 * 60 * 1000; // 10 minutes

/**
 * Fallback in-memory PKCE state store for environments without Redis.
 * Entries auto-expire via cleanup on access.
 * @type {Map<string, { codeVerifier: string, expiresAt: number }>}
 */
const pkceMemoryStore = new Map();

/**
 * In-memory store for completed OAuth results (keyed by state).
 * Flutter polls this until the result is available.
 * Entries are deleted after first read or after OAUTH_RESULT_TTL_MS.
 * @type {Map<string, { jwt: string, user: object, expiresAt: number }>}
 */
const oauthResultStore = new Map();
const OAUTH_RESULT_TTL_MS = 10 * 60 * 1000; // 10 minutes

/**
 * Auth Service — handles Swiggy OAuth 2.1 + PKCE token exchange and JWT session management.
 */
export class AuthService {
  constructor(prisma, redisClient = null) {
    this.prisma = prisma;
    this.redis = redisClient;
    this.jwtSecret = process.env.JWT_SECRET;
    this.encryptionKey = process.env.ENCRYPTION_KEY;
    this.redirectUri = process.env.SWIGGY_REDIRECT_URI || 'http://localhost:8080/api/v1/auth/callback';

    if (!this.jwtSecret) {
      throw new Error('JWT_SECRET environment variable is required');
    }
  }

  // ─── OAuth Result Store (for polling) ───────────────────────────────

  /**
   * Store the completed OAuth result so Flutter can poll for it.
   * @param {string} state  - The OAuth state nonce used as the key.
   * @param {{ jwt: string, user: object } | { error: string }} result
   */
  storeOAuthResult(state, result) {
    oauthResultStore.set(state, { ...result, expiresAt: Date.now() + OAUTH_RESULT_TTL_MS });
  }

  /**
   * Consume and return the OAuth result for a given state.
   * Returns null if not yet available or expired.
   * Deletes the entry once consumed so it can only be read once.
   */
  consumeOAuthResult(state) {
    const entry = oauthResultStore.get(state);
    if (!entry) return null;
    oauthResultStore.delete(state);
    if (Date.now() > entry.expiresAt) return null;
    const { expiresAt: _ttl, ...result } = entry;
    return result;
  }

  // ─── PKCE Helpers ────────────────────────────────────────────────────

  /**
   * Generate a cryptographically random PKCE code_verifier and derive
   * the S256 code_challenge from it.
   */
  _generatePkce() {
    const codeVerifier = crypto.randomBytes(32).toString('base64url');
    const codeChallenge = crypto
      .createHash('sha256')
      .update(codeVerifier)
      .digest('base64url');
    return { codeVerifier, codeChallenge };
  }

  /**
   * Persist { codeVerifier } against the given state nonce.
   * Uses Redis when available, falls back to in-memory Map.
   */
  async _storePkceState(state, codeVerifier) {
    if (this.redis) {
      try {
        await this.redis.set(
          `oauth_pkce:${state}`,
          codeVerifier,
          { EX: PKCE_TTL_MS / 1000 }
        );
        return;
      } catch (err) {
        logger.warn('Auth: Redis PKCE store failed, using memory fallback', { error: err.message });
      }
    }
    // Memory fallback
    pkceMemoryStore.set(state, { codeVerifier, expiresAt: Date.now() + PKCE_TTL_MS });
  }

  /**
   * Retrieve and delete the code_verifier for a given state nonce.
   * Returns null if not found or expired.
   */
  async _consumePkceState(state) {
    if (this.redis) {
      try {
        const verifier = await this.redis.getdel(`oauth_pkce:${state}`);
        return verifier || null;
      } catch (err) {
        logger.warn('Auth: Redis PKCE retrieve failed, trying memory fallback', { error: err.message });
      }
    }
    // Memory fallback
    const entry = pkceMemoryStore.get(state);
    if (!entry) return null;
    pkceMemoryStore.delete(state);
    if (Date.now() > entry.expiresAt) {
      logger.warn('Auth: PKCE state expired', { state });
      return null;
    }
    return entry.codeVerifier;
  }

  // ─── Public Auth Methods ─────────────────────────────────────────────

  /**
   * Generate the Swiggy OAuth 2.1 authorization URL with PKCE.
   * Stores the code_verifier server-side keyed by `state`.
   * Returns { url, state } for the Flutter app to open in a browser.
   */
  async getAuthorizationUrl() {
    const clientId = await getClientId();
    const { codeVerifier, codeChallenge } = this._generatePkce();
    const state = uuidv4();

    await this._storePkceState(state, codeVerifier);

    const params = new URLSearchParams({
      response_type: 'code',
      client_id: clientId,
      redirect_uri: this.redirectUri,
      code_challenge: codeChallenge,
      code_challenge_method: 'S256',
      state,
      scope: 'mcp:tools',
    });

    const url = `${SWIGGY_MCP_BASE_URL}/auth/authorize?${params.toString()}`;
    logger.info('Auth: Generated Swiggy OAuth URL', { state });
    return { url, state };
  }

  /**
   * Exchange an authorization code for Swiggy tokens using PKCE.
   * The code_verifier is looked up from server-side storage via `state`.
   * Returns { accessToken, expiresIn, scope }.
   */
  async exchangeCodeForTokens(code, state) {
    const codeVerifier = await this._consumePkceState(state);

    if (!codeVerifier) {
      throw new Error('Invalid or expired OAuth state. Please try logging in again.');
    }

    const clientId = await getClientId();

    logger.info('Auth: Exchanging authorization code for Swiggy tokens');

    const response = await fetch(`${SWIGGY_MCP_BASE_URL}/auth/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        grant_type: 'authorization_code',
        code,
        code_verifier: codeVerifier,
        client_id: clientId,
        redirect_uri: this.redirectUri,
      }),
    });

    if (!response.ok) {
      const text = await response.text();
      logger.error('Auth: Swiggy token exchange failed', { status: response.status, body: text });
      throw new Error(`Token exchange failed (${response.status}): ${text}`);
    }

    const data = await response.json();

    if (!data.access_token) {
      throw new Error('Swiggy token response missing access_token');
    }

    logger.info('Auth: Swiggy token exchange successful', { scope: data.scope });

    // Swiggy MCP doesn't return user profile in the token response —
    // we derive a stable user ID from the token's JWT sub claim if possible,
    // otherwise use a hash of the token itself as the stable Swiggy identifier.
    const swiggyId = this._extractSubFromJwt(data.access_token) ||
      crypto.createHash('sha256').update(data.access_token).digest('hex').slice(0, 16);

    return {
      swiggyId,
      accessToken: data.access_token,
      refreshToken: data.refresh_token || null,
      expiresIn: data.expires_in || 432000, // default 5 days per Swiggy docs
      scope: data.scope || 'mcp:tools',
    };
  }

  /**
   * Try to parse the `sub` claim from a JWT without verifying the signature.
   * Returns null if the token is opaque or malformed.
   */
  _extractSubFromJwt(token) {
    try {
      const [, payload] = token.split('.');
      if (!payload) return null;
      const decoded = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
      return decoded.sub || null;
    } catch {
      return null;
    }
  }

  /**
   * Handle the full OAuth callback: exchange code, create/update user, store tokens, create session.
   * `state` is used to retrieve the server-side PKCE verifier.
   */
  async handleCallback(code, state) {
    const tokens = await this.exchangeCodeForTokens(code, state);
    const swiggyUser = {
      swiggyId: tokens.swiggyId,
      // Swiggy MCP doesn't return profile in token response;
      // the app can call get_addresses or a profile tool to enrich later.
      email: null,
      name: null,
    };

    // Upsert user
    const user = await this.prisma.user.upsert({
      where: { swiggyId: swiggyUser.swiggyId },
      update: {
        email: swiggyUser.email,
        name: swiggyUser.name,
        updatedAt: new Date(),
      },
      create: {
        swiggyId: swiggyUser.swiggyId,
        email: swiggyUser.email,
        name: swiggyUser.name,
      },
    });

    // Store encrypted OAuth tokens
    // Delete any existing tokens for this user first (re-login replaces them)
    await this.prisma.oauthToken.deleteMany({ where: { userId: user.id } });

    const encryptedAccess = this.encryptionKey
      ? encrypt(tokens.accessToken, this.encryptionKey)
      : tokens.accessToken;
    const encryptedRefresh = tokens.refreshToken
      ? (this.encryptionKey ? encrypt(tokens.refreshToken, this.encryptionKey) : tokens.refreshToken)
      : null;

    await this.prisma.oauthToken.create({
      data: {
        user: { connect: { id: user.id } },
        accessToken: encryptedAccess,
        refreshToken: encryptedRefresh,
        expiresAt: new Date(Date.now() + tokens.expiresIn * 1000),
      },
    });

    // Create JWT session (delete stale sessions first)
    await this.prisma.session.deleteMany({ where: { userId: user.id } });
    const sessionToken = this.generateJwt(user.id);
    const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000); // 7 days

    await this.prisma.session.create({
      data: {
        user: { connect: { id: user.id } },
        jwtToken: sessionToken,
        expiresAt,
      },
    });


    logger.info('Auth: User authenticated successfully', { userId: user.id });

    return {
      jwt: sessionToken,
      user: {
        id: user.id,
        name: user.name,
        email: user.email,
        dietPref: user.dietPref,
      },
    };
  }

  /**
   * Generate a JWT token for the user.
   */
  generateJwt(userId) {
    return jwt.sign(
      { userId, type: 'session' },
      this.jwtSecret,
      { expiresIn: JWT_EXPIRY }
    );
  }

  /**
   * Verify a JWT token and return the payload.
   */
  verifyJwt(token) {
    try {
      return jwt.verify(token, this.jwtSecret);
    } catch (err) {
      logger.warn('Auth: JWT verification failed', { error: err.message });
      return null;
    }
  }

  /**
   * Get user profile with addresses.
   */
  async getUserProfile(userId) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        addresses: {
          orderBy: { isDefault: 'desc' },
        },
      },
    });

    if (!user) return null;

    return {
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
    };
  }

  /**
   * Logout — delete the BiteWise session and revoke the Swiggy token.
   */
  async logout(userId, jwtToken) {
    // Revoke Swiggy session first (best-effort)
    try {
      const swiggyToken = await this.getSwiggyToken(userId);
      if (swiggyToken) {
        await fetch(`${SWIGGY_MCP_BASE_URL}/auth/logout`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${swiggyToken}`,
          },
        });
        logger.info('Auth: Swiggy session revoked', { userId });
      }
    } catch (err) {
      logger.warn('Auth: Failed to revoke Swiggy token (non-fatal)', { error: err.message });
    }

    // Delete all BiteWise sessions for this token
    await this.prisma.session.deleteMany({
      where: { userId, jwtToken },
    });

    // Clean up stored OAuth tokens
    await this.prisma.oauthToken.deleteMany({ where: { userId } });

    logger.info('Auth: User logged out', { userId });
  }

  /**
   * Get the decrypted Swiggy access token for API calls.
   */
  async getSwiggyToken(userId) {
    const tokenRecord = await this.prisma.oauthToken.findFirst({
      where: { userId },
      orderBy: { createdAt: 'desc' },
    });

    if (!tokenRecord) return null;

    // Check if expired
    if (tokenRecord.expiresAt < new Date()) {
      logger.info('Auth: Swiggy token expired, needs refresh', { userId });
      // TODO: Implement token refresh with real Swiggy API
      return null;
    }

    return this.encryptionKey
      ? decrypt(tokenRecord.accessToken, this.encryptionKey)
      : tokenRecord.accessToken;
  }
}
