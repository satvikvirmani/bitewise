import { GoogleGenerativeAI } from '@google/generative-ai';
import logger from '../utils/logger.js';

/**
 * System prompt template for the BiteWise food ordering agent.
 * Instructs Gemini on how to parse user requests and orchestrate MCP tool calls.
 */
const SYSTEM_PROMPT = `You are BiteWise, a food ordering assistant integrated with Swiggy.
The user has connected their Swiggy account (OAuth token available).
Their delivery address is: {address}
Their dietary preference: {veg_preference}

Instructions:
1. Parse the food type, max budget (₹), min rating, max delivery time, and dietary constraints from the user's prompt.
2. Return a structured JSON response with the parsed intent and search parameters.
3. If the prompt is ambiguous or missing critical info, ask a clarifying question.
4. After receiving search results, rank them by: (rating × 0.4) + (value_for_money × 0.4) + (speed × 0.2)
5. Return the top 3–5 results as structured JSON with match scores.
6. If fewer than 3 results match, suggest relaxing the least important constraint.
7. Never place an order without explicit user confirmation.
8. Always be concise and helpful.

Response format for intent parsing:
{
  "type": "intent",
  "query": "the food item",
  "max_price": number or null,
  "min_rating": number or null,
  "max_eta_minutes": number or null,
  "diet": "veg" | "non_veg" | "both" | null,
  "cuisine": "string or null"
}

Response format for clarification:
{
  "type": "clarification",
  "message": "your question to the user",
  "suggestions": ["option1", "option2"]
}`;

/**
 * Agent Service — orchestrates Gemini API for natural language food ordering.
 */
export class AgentService {
  constructor(prisma, mcpService, authService) {
    this.prisma = prisma;
    this.mcpService = mcpService;
    this.authService = authService;
    this.genAI = null;
    this.model = null;

    const apiKey = process.env.GEMINI_API_KEY;
    if (apiKey) {
      this.genAI = new GoogleGenerativeAI(apiKey);
      this.model = this.genAI.getGenerativeModel({
        model: 'gemini-2.0-flash',
        generationConfig: {
          responseMimeType: 'application/json',
          temperature: 0.3,
        },
      });
      logger.info('Agent: Gemini API initialized');
    } else {
      logger.warn('Agent: GEMINI_API_KEY not set — using fallback intent parsing');
    }
  }

  /**
   * Process a user's food prompt.
   * Returns parsed intent, search results, or a clarification request.
   */
  async processPrompt(userId, prompt) {
    // Create agent session
    const session = await this.prisma.agentSession.create({
      data: {
        userId,
        prompt,
        status: 'active',
      },
    });

    // Get user context
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { addresses: { where: { isDefault: true } } },
    });

    const address = user?.addresses[0]?.fullAddress || 'Not set';
    const dietPref = user?.dietPref || 'both';

    let parsedIntent;

    if (this.model) {
      // Use Gemini to parse intent
      parsedIntent = await this.parseWithGemini(prompt, address, dietPref);
    } else {
      // Fallback: basic keyword parsing
      parsedIntent = this.parseWithFallback(prompt, dietPref);
    }

    // If clarification needed, return early
    if (parsedIntent.type === 'clarification') {
      await this.prisma.agentSession.update({
        where: { id: session.id },
        data: { parsedIntent },
      });

      return {
        session_id: session.id,
        status: 'clarification_needed',
        ...parsedIntent,
      };
    }

    // Fetch Swiggy access token for real MCP calls (null if not authenticated / dev mode)
    const swiggyToken = this.authService
      ? await this.authService.getSwiggyToken(userId).catch(() => null)
      : null;

    // Search restaurants via MCP (real or stub fallback)
    const searchResults = await this.mcpService.searchRestaurants(
      parsedIntent.query,
      address,
      {
        maxPrice: parsedIntent.max_price,
        minRating: parsedIntent.min_rating,
        maxEta: parsedIntent.max_eta_minutes,
        diet: parsedIntent.diet || dietPref,
        cuisine: parsedIntent.cuisine,
      },
      swiggyToken
    );

    // Rank results
    const rankedResults = this.rankResults(searchResults, parsedIntent);

    // Take top 5
    const topResults = rankedResults.slice(0, 5);

    // Generate AI reasons
    const resultsWithReasons = topResults.map((r, i) => ({
      rank: i + 1,
      ...r,
      ai_reason: this.generateReason(r, parsedIntent),
    }));

    // Update session
    await this.prisma.agentSession.update({
      where: { id: session.id },
      data: {
        parsedIntent,
        results: resultsWithReasons,
      },
    });

    // Generate summary message
    const message = this.generateSummary(resultsWithReasons, parsedIntent);

    return {
      session_id: session.id,
      status: 'success',
      parsed_intent: parsedIntent,
      results: resultsWithReasons,
      message,
    };
  }

  /**
   * Parse intent using Gemini API.
   */
  async parseWithGemini(prompt, address, dietPref) {
    try {
      const systemPrompt = SYSTEM_PROMPT
        .replace('{address}', address)
        .replace('{veg_preference}', dietPref);

      const result = await this.model.generateContent({
        contents: [
          { role: 'user', parts: [{ text: `${systemPrompt}\n\nUser request: "${prompt}"` }] },
        ],
      });

      const text = result.response.text();
      const parsed = JSON.parse(text);

      logger.info('Agent: Gemini parsed intent', { type: parsed.type });
      return parsed;
    } catch (err) {
      logger.error('Agent: Gemini parsing failed, using fallback', { error: err.message });
      return this.parseWithFallback(prompt, dietPref);
    }
  }

  /**
   * Fallback intent parser — basic keyword extraction.
   * Used when Gemini API is not available.
   */
  parseWithFallback(prompt, dietPref) {
    const lower = prompt.toLowerCase();

    // Extract price constraint
    const priceMatch = lower.match(/(?:under|below|max|<|₹)\s*₹?\s*(\d+)/);
    const maxPrice = priceMatch ? parseInt(priceMatch[1]) : null;

    // Extract rating constraint
    const ratingMatch = lower.match(/(?:rating|rated)\s*(?:above|over|>|min)?\s*(\d+\.?\d*)/);
    const minRating = ratingMatch ? parseFloat(ratingMatch[1]) : null;

    // Extract ETA constraint
    const etaMatch = lower.match(/(?:within|under|<)\s*(\d+)\s*(?:min|minutes)/);
    const maxEta = etaMatch ? parseInt(etaMatch[1]) : null;

    // Extract diet preference
    let diet = dietPref;
    if (lower.includes('veg') && !lower.includes('non-veg') && !lower.includes('non veg')) {
      diet = 'veg';
    } else if (lower.includes('non-veg') || lower.includes('non veg') || lower.includes('nonveg')) {
      diet = 'non_veg';
    }

    // Extract query (remove constraint phrases)
    let query = prompt
      .replace(/under\s*₹?\s*\d+/gi, '')
      .replace(/below\s*₹?\s*\d+/gi, '')
      .replace(/max\s*₹?\s*\d+/gi, '')
      .replace(/rating\s*(?:above|over|>|min)?\s*\d+\.?\d*/gi, '')
      .replace(/(?:within|under|<)\s*\d+\s*(?:min|minutes)/gi, '')
      .replace(/\b(?:veg|non-?veg|vegetarian)\b/gi, '')
      .replace(/[,.]?\s*delivered?\s*/gi, '')
      .replace(/\s+/g, ' ')
      .trim();

    // If query is too short, use the original prompt
    if (query.length < 3) {
      query = prompt.split(',')[0].trim().split(' ').slice(0, 3).join(' ');
    }

    return {
      type: 'intent',
      query,
      max_price: maxPrice,
      min_rating: minRating,
      max_eta_minutes: maxEta,
      diet,
      cuisine: null,
    };
  }

  /**
   * Rank results by: (rating × 0.4) + (value_for_money × 0.4) + (speed × 0.2)
   */
  rankResults(results, intent) {
    const maxPrice = intent.max_price || 500;
    const maxEta = intent.max_eta_minutes || 60;

    return results
      .map(r => {
        const effectivePrice = r.effective_price || r.price;
        const ratingScore = (r.rating / 5) * 100;
        const valueScore = Math.max(0, (1 - effectivePrice / maxPrice) * 100);
        const speedScore = Math.max(0, (1 - r.eta_minutes / maxEta) * 100);

        const matchScore = Math.round(
          (ratingScore * 0.4) + (valueScore * 0.4) + (speedScore * 0.2)
        );

        return { ...r, match_score: Math.min(99, Math.max(1, matchScore)) };
      })
      .sort((a, b) => b.match_score - a.match_score);
  }

  /**
   * Generate an AI reason for why a result was ranked.
   */
  generateReason(result, intent) {
    const reasons = [];

    if (result.rating >= 4.5) reasons.push('highly rated');
    else if (result.rating >= 4.0) reasons.push('well-rated');

    if (result.offer) reasons.push(`with ${result.offer}`);

    if (result.eta_minutes <= 30) reasons.push('fast delivery');

    if (intent.max_price && result.effective_price <= intent.max_price * 0.8) {
      reasons.push('great value');
    }

    if (reasons.length === 0) reasons.push('good match for your request');

    return `${reasons.join(', ')} in your area`;
  }

  /**
   * Generate summary message for the results.
   */
  generateSummary(results, intent) {
    if (results.length === 0) {
      return `No results found for "${intent.query}". Try relaxing your constraints.`;
    }

    const best = results[0];
    let msg = `Found ${results.length} great options for ${intent.query}.`;

    if (best.offer) {
      msg += ` ${best.name} is ${best.offer} right now!`;
    }

    return msg;
  }

  /**
   * Handle a clarification response from the user.
   */
  async handleClarification(sessionId, userId, response) {
    const session = await this.prisma.agentSession.findUnique({
      where: { id: sessionId },
    });

    if (!session || session.userId !== userId) {
      throw new Error('Session not found');
    }

    // Re-process with the clarification as a new prompt
    const newPrompt = `${session.prompt}. ${response}`;

    return this.processPrompt(userId, newPrompt);
  }
}
