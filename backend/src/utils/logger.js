import winston from 'winston';

const { combine, timestamp, printf, colorize, errors } = winston.format;

// Custom format — structured JSON in production, readable in dev
const devFormat = printf(({ level, message, timestamp, stack, ...meta }) => {
  const metaStr = Object.keys(meta).length ? ` ${JSON.stringify(meta)}` : '';
  return `${timestamp} [${level}]: ${stack || message}${metaStr}`;
});

const prodFormat = combine(
  timestamp(),
  errors({ stack: true }),
  winston.format.json()
);

const logger = winston.createLogger({
  level: process.env.LOG_LEVEL || 'info',
  format: process.env.NODE_ENV === 'production'
    ? prodFormat
    : combine(
        colorize(),
        timestamp({ format: 'HH:mm:ss' }),
        errors({ stack: true }),
        devFormat
      ),
  transports: [
    new winston.transports.Console(),
  ],
  // Never log sensitive data
  defaultMeta: { service: 'bitewise-api' },
});

// Prevent logging tokens, passwords, or PII
logger.sanitize = (obj) => {
  if (!obj) return obj;
  const sanitized = { ...obj };
  const sensitiveKeys = ['password', 'token', 'accessToken', 'refreshToken', 'jwt', 'secret', 'authorization'];
  for (const key of Object.keys(sanitized)) {
    if (sensitiveKeys.some(sk => key.toLowerCase().includes(sk.toLowerCase()))) {
      sanitized[key] = '[REDACTED]';
    }
  }
  return sanitized;
};

export default logger;
