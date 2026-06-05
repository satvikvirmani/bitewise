import { Router } from 'express';
import logger from '../utils/logger.js';

/**
 * Agent Routes — /api/v1/agent/*
 * Handles AI-powered food ordering prompts and clarifications.
 */
export function createAgentRouter(agentService) {
  const router = Router();

  /**
   * POST /agent/prompt
   * Submit a natural language food prompt.
   * Returns parsed intent + ranked results, or a clarification request.
   */
  router.post('/prompt', async (req, res) => {
    try {
      const { prompt } = req.body;

      if (!prompt || typeof prompt !== 'string' || prompt.trim().length === 0) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'A non-empty food prompt is required',
        });
      }

      if (prompt.length > 500) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'Prompt must be under 500 characters',
        });
      }

      logger.info('Agent: Processing prompt', { userId: req.user.id, promptLength: prompt.length });

      const result = await agentService.processPrompt(req.user.id, prompt.trim());

      res.json(result);
    } catch (err) {
      logger.error('Agent: Prompt processing failed', { error: err.message, stack: err.stack });
      res.status(500).json({
        error: 'agent_error',
        message: 'Failed to process your food request. Please try again.',
      });
    }
  });

  /**
   * POST /agent/clarify
   * Submit a clarification response to an ongoing agent session.
   */
  router.post('/clarify', async (req, res) => {
    try {
      const { session_id, response } = req.body;

      if (!session_id || !response) {
        return res.status(400).json({
          error: 'invalid_request',
          message: 'session_id and response are required',
        });
      }

      const result = await agentService.handleClarification(session_id, req.user.id, response);

      res.json(result);
    } catch (err) {
      logger.error('Agent: Clarification failed', { error: err.message });

      if (err.message === 'Session not found') {
        return res.status(404).json({
          error: 'not_found',
          message: 'Agent session not found',
        });
      }

      res.status(500).json({
        error: 'agent_error',
        message: 'Failed to process clarification. Please try again.',
      });
    }
  });

  return router;
}
