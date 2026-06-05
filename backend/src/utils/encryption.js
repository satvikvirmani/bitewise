import crypto from 'crypto';

const ALGORITHM = 'aes-256-gcm';
const IV_LENGTH = 16;
const TAG_LENGTH = 16;
const ENCODING = 'hex';

/**
 * Encrypt a plaintext string using AES-256-GCM.
 * Returns a combined string: iv:encrypted:authTag
 */
export function encrypt(plaintext, encryptionKey) {
  if (!encryptionKey) {
    throw new Error('ENCRYPTION_KEY is required for token encryption');
  }

  const key = Buffer.from(encryptionKey, 'hex');
  if (key.length !== 32) {
    throw new Error('ENCRYPTION_KEY must be 64 hex characters (32 bytes)');
  }

  const iv = crypto.randomBytes(IV_LENGTH);
  const cipher = crypto.createCipheriv(ALGORITHM, key, iv);

  let encrypted = cipher.update(plaintext, 'utf8', ENCODING);
  encrypted += cipher.final(ENCODING);

  const authTag = cipher.getAuthTag().toString(ENCODING);

  return `${iv.toString(ENCODING)}:${encrypted}:${authTag}`;
}

/**
 * Decrypt a combined string (iv:encrypted:authTag) using AES-256-GCM.
 */
export function decrypt(encryptedPayload, encryptionKey) {
  if (!encryptionKey) {
    throw new Error('ENCRYPTION_KEY is required for token decryption');
  }

  const key = Buffer.from(encryptionKey, 'hex');
  if (key.length !== 32) {
    throw new Error('ENCRYPTION_KEY must be 64 hex characters (32 bytes)');
  }

  const parts = encryptedPayload.split(':');
  if (parts.length !== 3) {
    throw new Error('Invalid encrypted payload format');
  }

  const [ivHex, encrypted, authTagHex] = parts;
  const iv = Buffer.from(ivHex, ENCODING);
  const authTag = Buffer.from(authTagHex, ENCODING);

  const decipher = crypto.createDecipheriv(ALGORITHM, key, iv);
  decipher.setAuthTag(authTag);

  let decrypted = decipher.update(encrypted, ENCODING, 'utf8');
  decrypted += decipher.final('utf8');

  return decrypted;
}

/**
 * Generate a random encryption key (64 hex chars = 32 bytes).
 */
export function generateEncryptionKey() {
  return crypto.randomBytes(32).toString('hex');
}
