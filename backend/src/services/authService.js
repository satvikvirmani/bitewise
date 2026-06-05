import jwt from 'jsonwebtoken';
import { v4 as uuidv4 } from 'uuid';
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

    if (!this.jwtSecret) {
      throw new Error('JWT_SECRET environment variable is required');
    }
  }

  /**
   * Generate the Swiggy OAuth authorization URL.
   * STUBBED — returns a mock redirect URL until real credentials are available.
   */
  getAuthorizationUrl() {
    // TODO: Replace with real Swiggy OAuth URL when credentials are obtained
    // Real implementation would be:
    // const params = new URLSearchParams({
    //   client_id: process.env.SWIGGY_CLIENT_ID,
    //   redirect_uri: process.env.SWIGGY_REDIRECT_URI,
    //   response_type: 'code',
    //   scope: 'orders profile addresses',
    //   code_challenge: codeChallenge,
    //   code_challenge_method: 'S256',
    // });
    // return `${process.env.SWIGGY_OAUTH_URL}/authorize?${params}`;

    logger.info('Auth: Generating stubbed OAuth URL');
    return {
      url: 'https://oauth.swiggy.com/authorize?stubbed=true',
      state: uuidv4(),
    };
  }

  /**
   * Exchange an authorization code for Swiggy tokens.
   * STUBBED — returns mock user data and tokens.
   */
  async exchangeCodeForTokens(code, codeVerifier) {
    // TODO: Replace with real token exchange when Swiggy OAuth is available
    // Real implementation would POST to Swiggy's token endpoint with:
    // { code, code_verifier, client_id, client_secret, grant_type: 'authorization_code' }

    logger.info('Auth: Exchanging code for tokens (stubbed)');

    const mockSwiggyUser = {
      swiggyId: `swiggy_user_${uuidv4().slice(0, 8)}`,
      email: 'user@example.com',
      name: 'BiteWise User',
    };

    const mockTokens = {
      accessToken: `mock_access_${uuidv4()}`,
      refreshToken: `mock_refresh_${uuidv4()}`,
      expiresIn: 3600, // 1 hour
    };

    return { user: mockSwiggyUser, tokens: mockTokens };
  }

  /**
   * Handle the full OAuth callback: exchange code, create/update user, store tokens, create session.
   */
  async handleCallback(code, codeVerifier) {
    const { user: swiggyUser, tokens } = await this.exchangeCodeForTokens(code, codeVerifier);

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
   * Logout — delete the session.
   */
  async logout(userId, jwtToken) {
    await this.prisma.session.deleteMany({
      where: { userId, jwtToken },
    });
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
