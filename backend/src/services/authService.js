import jwt from 'jsonwebtoken';
import { v4 as uuidv4 } from 'uuid';
import crypto from 'node:crypto';
import { encrypt, decrypt } from '../utils/encryption.js';
import logger from '../utils/logger.js';

const JWT_EXPIRY = '7d';

/**
 * Auth Service — handles Swiggy OAuth token exchange and JWT session management.
 * Currently STUBBED — Swiggy OAuth credentials not yet available.
 * When real credentials are obtained, replace the stubbed methods.
 */
export class AuthService {
  constructor(prisma) {
    this.prisma = prisma;
    this.jwtSecret = process.env.JWT_SECRET;
    this.encryptionKey = process.env.ENCRYPTION_KEY;
    this.clientId = process.env.SWIGGY_CLIENT_ID || null;
    this.pendingVerifiers = new Map(); // state -> codeVerifier

    if (!this.jwtSecret) {
      throw new Error('JWT_SECRET environment variable is required');
    }
  }

  /**
   * Lazily fetches or registers a client ID using Dynamic Client Registration (DCR).
   */
  async getClientId() {
    if (this.clientId) return this.clientId;
    
    logger.info('Auth: Performing Dynamic Client Registration (DCR)');
    const response = await fetch('https://mcp.swiggy.com/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        client_name: 'BiteWise',
        redirect_uris: [process.env.SWIGGY_REDIRECT_URI || 'http://localhost:3000/auth/callback']
      })
    });
    
    if (!response.ok) {
      const errorText = await response.text();
      logger.error('Auth: DCR failed', { status: response.status, response: errorText });
      throw new Error(`DCR failed: ${response.status}`);
    }
    const data = await response.json();
    this.clientId = data.client_id;
    logger.info('Auth: DCR successful', { clientId: this.clientId });
    return this.clientId;
  }

  /**
   * Generate the Swiggy OAuth PKCE authorization URL.
   */
  async getAuthorizationUrl() {
    const clientId = await this.getClientId();
    
    const codeVerifier = crypto.randomBytes(32).toString('base64url');
    const codeChallenge = crypto
      .createHash('sha256')
      .update(codeVerifier)
      .digest('base64url');
      
    const state = uuidv4();
    
    const params = new URLSearchParams({
      response_type: 'code',
      client_id: clientId,
      redirect_uri: process.env.SWIGGY_REDIRECT_URI || 'http://localhost:3000/auth/callback',
      code_challenge: codeChallenge,
      code_challenge_method: 'S256',
      state: state,
      scope: 'mcp:tools'
    });
    
    const url = `https://mcp.swiggy.com/auth/authorize?${params}`;
    logger.info('Auth: Generated PKCE OAuth URL');

    // Store verifier keyed by state for 10 minutes
    this.pendingVerifiers.set(state, codeVerifier);
    setTimeout(() => this.pendingVerifiers.delete(state), 10 * 60 * 1000);
    
    return { url, state, codeVerifier };
  }

  /**
   * Exchange an authorization code for Swiggy tokens via actual token endpoint.
   */
  async exchangeCodeForTokens(code, codeVerifier, redirectUri) {
    logger.info('Auth: Exchanging code for tokens with Swiggy API');

    const clientId = await this.getClientId();

    const response = await fetch('https://mcp.swiggy.com/auth/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        grant_type: 'authorization_code',
        code,
        code_verifier: codeVerifier,
        client_id: clientId,
        redirect_uri: redirectUri || process.env.SWIGGY_REDIRECT_URI || 'http://localhost:3000/auth/callback'
      })
    });

    if (!response.ok) {
      const errorText = await response.text();
      logger.error('Auth: Token exchange failed', { status: response.status, response: errorText });
      throw new Error(`Token exchange failed: ${response.status}`);
    }

    const data = await response.json();
    
    // Attempt to decode the JWT access_token to extract user sub/email
    const decodedToken = jwt.decode(data.access_token);
    
    const swiggyUser = {
      swiggyId: decodedToken?.sub || `swiggy_user_${uuidv4().slice(0, 8)}`,
      email: decodedToken?.email || 'user@example.com',
      name: decodedToken?.name || 'BiteWise User',
    };

    const tokens = {
      accessToken: data.access_token,
      refreshToken: data.refresh_token || `mock_refresh_${uuidv4()}`,
      expiresIn: data.expires_in || 432000, // Default 5 days
    };

    return { user: swiggyUser, tokens };
  }

  /**
   * Handle the full OAuth callback: exchange code, create/update user, store tokens, create session.
   */
  async handleCallback(code, codeVerifier, redirectUri) {
    const { user: swiggyUser, tokens } = await this.exchangeCodeForTokens(code, codeVerifier, redirectUri);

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
    const encryptedAccess = this.encryptionKey
      ? encrypt(tokens.accessToken, this.encryptionKey)
      : tokens.accessToken;
    const encryptedRefresh = this.encryptionKey
      ? encrypt(tokens.refreshToken, this.encryptionKey)
      : tokens.refreshToken;

    await this.prisma.oauthToken.create({
      data: {
        userId: user.id,
        accessToken: encryptedAccess,
        refreshToken: encryptedRefresh,
        expiresAt: new Date(Date.now() + tokens.expiresIn * 1000),
      },
    });

    // Create JWT session
    const sessionToken = this.generateJwt(user.id);
    const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000); // 7 days

    await this.prisma.session.create({
      data: {
        userId: user.id,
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
   * Logout — delete the session and revoke Swiggy tokens.
   */
  async logout(userId, jwtToken) {
    // Attempt to revoke Swiggy session first
    try {
      const swiggyToken = await this.getSwiggyToken(userId);
      if (swiggyToken) {
        await fetch('https://mcp.swiggy.com/auth/logout', {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${swiggyToken}`
          }
        });
        logger.info('Auth: Revoked Swiggy session', { userId });
      }
    } catch (err) {
      logger.error('Auth: Failed to revoke Swiggy session', { error: err.message });
    }

    await this.prisma.session.deleteMany({
      where: { userId, jwtToken },
    });
    
    // Also drop OAuth tokens to be safe
    await this.prisma.oauthToken.deleteMany({
      where: { userId }
    });

    logger.info('Auth: User logged out locally', { userId });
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
