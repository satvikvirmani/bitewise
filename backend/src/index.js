import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import { PrismaClient } from '@prisma/client';
import logger from './utils/logger.js';
import { getClientId } from './utils/swiggyDcr.js';
import { AuthService } from './services/authService.js';
import { McpService } from './services/mcpService.js';
import { AgentService } from './services/agentService.js';
import { createAuthRouter } from './routes/auth.js';
import { createUserRouter } from './routes/user.js';
import { createAgentRouter } from './routes/agent.js';
import { createOrderRouter } from './routes/orders.js';
import { authMiddleware } from './middleware/auth.js';

// ─── Initialize services ────────────────────────────────────────────

const prisma = new PrismaClient({
  log: process.env.NODE_ENV === 'development' ? ['query', 'warn', 'error'] : ['error'],
});

const authService = new AuthService(prisma);
const mcpService = new McpService();
const agentService = new AgentService(prisma, mcpService, authService);

// ─── Express app ─────────────────────────────────────────────────────

const app = express();
const PORT = process.env.PORT || 8080;

// ─── Global middleware ───────────────────────────────────────────────

app.use(helmet());
app.use(cors({
  origin: process.env.CORS_ORIGIN || '*',
  methods: ['GET', 'POST', 'PATCH', 'DELETE'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}));
app.use(express.json({ limit: '1mb' }));

// Request logging
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    const duration = Date.now() - start;
    logger.info(`${req.method} ${req.path}`, {
      status: res.statusCode,
      duration: `${duration}ms`,
    });
  });
  next();
});

// ─── Routes ──────────────────────────────────────────────────────────

// Health check
app.get('/health', (req, res) => {
  res.json({ status: 'ok', service: 'bitewise-api', timestamp: new Date().toISOString() });
});

// API v1
const apiRouter = express.Router();

// Public routes (no auth required)
apiRouter.use('/auth', createAuthRouter(authService));

// Protected routes (auth required)
const protect = authMiddleware(authService);
apiRouter.use('/user', protect, createUserRouter(prisma, authService, mcpService));

apiRouter.use('/agent', protect, createAgentRouter(agentService));
apiRouter.use('/orders', protect, createOrderRouter(prisma, mcpService));

// Order confirmation lives under /agent/confirm but uses order logic
apiRouter.post('/agent/confirm', protect, createOrderRouter(prisma, mcpService));

app.use('/api/v1', apiRouter);

// ─── Error handling ──────────────────────────────────────────────────

// 404 handler
app.use((req, res) => {
  res.status(404).json({
    error: 'not_found',
    message: `Route ${req.method} ${req.path} not found`,
  });
});

// Global error handler
app.use((err, req, res, _next) => {
  logger.error('Unhandled error', { error: err.message, stack: err.stack });
  res.status(500).json({
    error: 'internal_error',
    message: process.env.NODE_ENV === 'production'
      ? 'An unexpected error occurred'
      : err.message,
  });
});

// ─── Start server ────────────────────────────────────────────────────

async function start() {
  try {
    // Connect to database
    await prisma.$connect();
    logger.info('Database connected');

    // Pre-register BiteWise as an OAuth client with Swiggy MCP (DCR).
    // This is non-fatal — it will retry automatically on the first login request.
    try {
      await getClientId();
    } catch (err) {
      logger.warn('Swiggy DCR pre-flight failed (will retry on first login)', { error: err.message });
    }

    app.listen(PORT, () => {
      logger.info(`🍽️  BiteWise API running on port ${PORT}`);
      logger.info(`   Environment: ${process.env.NODE_ENV || 'development'}`);
      logger.info(`   MCP endpoint: ${process.env.SWIGGY_MCP_FOOD_URL || 'https://mcp.swiggy.com/food'}`);
      logger.info(`   Gemini: ${process.env.GEMINI_API_KEY ? 'Connected' : 'Fallback mode'}`);
    });
  } catch (err) {
    logger.error('Failed to start server', { error: err.message });
    process.exit(1);
  }
}

// Graceful shutdown
process.on('SIGINT', async () => {
  logger.info('Shutting down gracefully...');
  await prisma.$disconnect();
  process.exit(0);
});

process.on('SIGTERM', async () => {
  logger.info('Shutting down gracefully...');
  await prisma.$disconnect();
  process.exit(0);
});

start();

export default app;
