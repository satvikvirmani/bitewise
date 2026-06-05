# 🍽️ BiteWise — MVP Product Plan

> *One prompt. The perfect meal.*

**Version:** 1.1  
**Date:** June 2026  
**Scope:** MVP — Swiggy Food Integration  
**Auth Strategy:** OAuth 2.0  
**Platform:** iOS & Android (Phone Only)  
**Framework:** Flutter  
**Navigation:** Tab-based  
**Offline Support:** No  

---

## Table of Contents

1. [Vision & Overview](#1-vision--overview)
2. [Goals & Success Metrics](#2-goals--success-metrics)
3. [User Personas](#3-user-personas)
4. [System Architecture](#4-system-architecture)
5. [Tech Stack](#5-tech-stack)
6. [Authentication Flow — OAuth](#6-authentication-flow--oauth)
7. [User Journey & Core Flows](#7-user-journey--core-flows)
8. [Feature Scope — MVP](#8-feature-scope--mvp)
9. [MCP Integration Layer](#9-mcp-integration-layer)
10. [API Design](#10-api-design)
11. [Database Schema](#11-database-schema)
12. [Frontend Design](#12-frontend-design)
13. [Development Phases & Timeline](#13-development-phases--timeline)
14. [Out of Scope for MVP](#14-out-of-scope-for-mvp)
15. [Risks & Mitigations](#15-risks--mitigations)

---

## 1. Vision & Overview

**BiteWise** is an AI-powered food ordering agent that converts a single natural language prompt into a placed Swiggy order — automatically surfacing the best restaurant options based on the user's preferences, budget, rating requirements, and dietary constraints.

Instead of scrolling through hundreds of restaurants, filtering manually, and comparing menus, the user simply says:

> *"Get me a biryani under ₹300, rating above 4.2, delivered in under 40 minutes."*

BiteWise handles everything from there — searching, filtering, ranking, presenting options, and placing the order with one confirmation tap.

### What Makes BiteWise Different

| Traditional Swiggy | BiteWise |
|---|---|
| User browses & filters manually | User describes what they want in plain English |
| Multiple taps and scrolls | One prompt → ranked shortlist |
| No memory of preferences | Learns from past orders |
| No budget guardrails | Hard + soft constraints enforced by AI |
| Static search results | Agent re-ranks by value, not just relevance |

---

## 2. Goals & Success Metrics

### MVP Goals

- Let users log in via Swiggy OAuth and connect their existing account
- Accept a natural language food request with constraints
- Use the Swiggy Food MCP server to search, filter, and rank results
- Present the top 3–5 options with key details (price, rating, ETA, highlights)
- Confirm and place the order with a single user action
- Display live order status post-placement

### Success Metrics (MVP KPIs)

| Metric | Target |
|---|---|
| Time from prompt to order placed | < 60 seconds |
| Successful order placement rate | > 90% |
| User-confirmed "right match" rate | > 80% (via post-order feedback) |
| OAuth login success rate | > 95% |
| Average options surfaced per query | 3–5 (not overwhelming) |
| DAU after 2 weeks of pilot | 50+ testers |

---

## 3. User Personas

### Persona 1 — The Busy Professional
> **Rahul, 29, Software Engineer, Hyderabad**  
> Orders lunch and dinner from Swiggy 5x/week. Has no time to browse. Knows what he wants — just wants it fast with no decision fatigue. Values delivery speed and value for money.

### Persona 2 — The Health-Conscious Eater
> **Priya, 26, UX Designer, Bangalore**  
> Very specific dietary needs — no onion/garlic, high protein, calorie-aware. Currently spends 10 minutes every order manually reading menus. Would love an agent that filters by dietary tags automatically.

### Persona 3 — The Budget Traveller
> **Arjun, 22, Student, Mumbai**  
> Has a strict ₹150–200 budget per meal. Wants the best-rated food within his price band, not just the cheapest. Cares about portion size and ratings.

---

## 4. System Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│              iOS DEVICE  ·  ANDROID DEVICE (Phone Only)         │
│                                                                 │
│   ┌──────────────────────────────────────────────────────────┐  │
│   │           BiteWise Flutter App (iOS & Android)           │  │
│   │   ┌────────────┐  ┌────────────────┐  ┌──────────────┐  │  │
│   │   │ Auth Screen│  │ Prompt Chat UI │  │ Order Status │  │  │
│   │   └────────────┘  └────────────────┘  └──────────────┘  │  │
│   │   ──────────────────────────────────────────────────────  │  │
│   │   🏠 Order  │  🕐 History  │  👤 Profile   (Tab Bar)    │  │
│   └──────────────────────────┬───────────────────────────────┘  │
└─────────────────────────────-│──────────────────────────────────┘
                               │ HTTPS / REST
                               ▼
┌─────────────────────────────────────────────────────────────────┐
│                     BiteWise Backend (Node.js)                  │
│                                                                 │
│  ┌──────────────┐   ┌──────────────┐   ┌─────────────────────┐ │
│  │  Auth Service│   │  Agent Layer │   │  Order Manager      │ │
│  │  (OAuth 2.0) │   │  (Orchestr.) │   │  (Status Tracking)  │ │
│  └──────────────┘   └──────┬───────┘   └─────────────────────┘ │
│                            │                                    │
│                    ┌───────▼────────┐                           │
│                    │  Claude API    │                           │
│                    │ (claude-sonnet)│                           │
│                    └───────┬────────┘                           │
│                            │ MCP Tool Calls                     │
│                            ▼                                    │
│                    ┌───────────────┐                            │
│                    │ Swiggy Food   │                            │
│                    │  MCP Server   │                            │
│                    └───────────────┘                            │
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │                  PostgreSQL Database                     │  │
│  │   Users · Sessions · Order History · Preferences        │  │
│  └──────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

### Data Flow Summary

1. User logs in via **Swiggy OAuth** → BiteWise stores access token securely
2. User types a natural language food prompt in the **Chat UI**
3. Backend passes prompt + user context to **Claude API**
4. Claude reasons over the prompt and makes structured **MCP tool calls** to Swiggy Food
5. Swiggy returns restaurant/dish data → Claude **ranks and formats** the top options
6. Frontend **displays shortlist** with key details; user picks one and confirms
7. Claude places the order via **MCP order tool** using stored OAuth token
8. Order status is **polled and displayed** live in the UI

---

## 5. Tech Stack

### Mobile App (Flutter)

| Layer | Technology | Rationale |
|---|---|---|
| Framework | Flutter 3.x (Dart) | Single codebase for iOS + Android, native performance |
| State Management | Riverpod 2.x | Scalable, testable, compile-safe state for Flutter |
| Navigation | GoRouter + BottomNavigationBar | Tab-based routing with deep-link support |
| Auth Handling | flutter_appauth | OAuth 2.0 PKCE on mobile; handles Custom Tab / ASWebAuthentication |
| Secure Storage | flutter_secure_storage | Encrypted keychain (iOS) / EncryptedSharedPrefs (Android) for tokens |
| HTTP Client | Dio | Interceptors for JWT attachment + token refresh |
| Chat UI | Custom ScrollableWidget | Tailored bubble-style prompt-to-order UX |
| Push Notifications | firebase_messaging | Order status push alerts |
| Env Config | flutter_dotenv | Per-environment variable management |
| App Distribution | TestFlight (iOS) · Firebase App Distribution (Android) | Pilot testing channels |

### Backend

| Layer | Technology | Rationale |
|---|---|---|
| Runtime | Node.js 20 (LTS) | Non-blocking I/O, great for agent workflows |
| Framework | Express.js | Minimal, flexible routing |
| AI Agent | Claude API (`claude-sonnet-4-20250514`) | Native MCP support, reasoning quality |
| MCP Client | Anthropic MCP SDK | Official SDK for tool orchestration |
| Auth | OAuth 2.0 + JWT sessions | Swiggy OAuth + stateless sessions |
| ORM | Prisma | Type-safe DB access |
| Database | PostgreSQL | Reliable, relational, scales well |
| Caching | Redis | Token caching, rate limit state |
| Environment | Docker + Docker Compose | Reproducible dev and prod environments |

### Infrastructure

| Component | Technology |
|---|---|
| Backend Hosting | AWS EC2 / Railway (MVP) |
| Database | Supabase (managed PostgreSQL) |
| Secrets | AWS Secrets Manager |
| Logging | Winston + Logtail |
| Monitoring | Sentry (errors — Flutter + backend SDKs) + Uptime Robot |
| iOS Distribution (Pilot) | TestFlight |
| Android Distribution (Pilot) | Firebase App Distribution |
| Push Notifications | Firebase Cloud Messaging (FCM) |
| CI/CD | GitHub Actions → build Flutter IPA/APK → upload to TestFlight / Firebase |

---

## 6. Authentication Flow — OAuth

BiteWise uses **OAuth 2.0 with PKCE** to authenticate users through their existing Swiggy accounts via `flutter_appauth`. On iOS, this opens an **ASWebAuthenticationSession** (in-app browser); on Android, a **Chrome Custom Tab**. BiteWise never sees or stores the user's Swiggy password, and the auth flow never leaves the device's trusted browser context.

### OAuth Flow Diagram

```
User                BiteWise Flutter App   BiteWise Backend       Swiggy OAuth
 │                        │                      │                     │
 │   Tap "Login           │                      │                     │
 │   with Swiggy"         │                      │                     │
 │──────────────────────► │                      │                     │
 │                        │  flutter_appauth     │                     │
 │                        │  generates PKCE      │                     │
 │                        │  code_verifier +     │                     │
 │                        │  code_challenge      │                     │
 │                        │                      │                     │
 │                        │  Open ASWebAuth (iOS) / Chrome Tab (Android)       │
 │                        │─────────────────────────────────────────► │
 │                        │                      │                     │
 │   Swiggy Login Screen  │                      │                     │
 │◄───────────────────────────────────────────────────────────────── │
 │   User enters Swiggy credentials             │                     │
 │─────────────────────────────────────────────────────────────────► │
 │                        │                      │                     │
 │                        │  Deep link callback: bitewise://auth/callback      │
 │                        │◄───────────────────────────────────────── │
 │                        │                      │                     │
 │                        │  POST /auth/callback │                     │
 │                        │  { code, verifier }  │                     │
 │                        │─────────────────────►│                     │
 │                        │                      │  Exchange code      │
 │                        │                      │  for tokens         │
 │                        │                      │───────────────────► │
 │                        │                      │                     │
 │                        │                      │  access_token +     │
 │                        │                      │  refresh_token      │
 │                        │                      │◄─────────────────── │
 │                        │                      │                     │
 │                        │  JWT session token   │                     │
 │                        │◄─────────────────────│                     │
 │                        │                      │                     │
 │                        │  Store JWT +         │                     │
 │                        │  tokens in           │                     │
 │                        │  flutter_secure_storage                    │
 │   Logged in ✓          │                      │                     │
 │◄────────────────────── │                      │                     │
```

### Token Management

- **Access Token** — stored encrypted via `flutter_secure_storage` (Keychain on iOS, EncryptedSharedPreferences on Android)
- **Refresh Token** — stored in `flutter_secure_storage`; used to silently renew access tokens
- **JWT Session** — issued by BiteWise backend, 7-day expiry, stored in `flutter_secure_storage` alongside tokens
- **Token Refresh** — automatic via Dio interceptor before any API call if token is within 5 minutes of expiry

### Redirect URIs

```
iOS & Android:   bitewise://auth/callback          (custom scheme deep link)
iOS (Universal): https://bitewise.app/auth/callback (Universal Link fallback)
Android (App):   https://bitewise.app/auth/callback (App Link fallback)
```

> **Deep Link Setup:** iOS requires an Associated Domains entitlement (`applinks:bitewise.app`). Android requires an Intent Filter in `AndroidManifest.xml` with `android:scheme="bitewise"`. Both are handled by `flutter_appauth`'s configuration.

---

## 7. User Journey & Core Flows

### Flow 1 — First-Time User

```
App Launch (Splash Screen)
    │
    ▼
Login Screen
"Login with Swiggy" button
    │
    ▼
flutter_appauth opens ASWebAuth (iOS) / Chrome Custom Tab (Android)
Swiggy OAuth consent screen
    │
    ▼
Deep link callback → bitewise://auth/callback
Tokens stored in flutter_secure_storage
    │
    ▼
Onboarding Screen 1: "Set your delivery address"
    │
    ▼
Onboarding Screen 2: Dietary preferences (veg/non-veg)
    │
    ▼
Main App Shell — Tab Bar loads
  🏠 Order tab (active, "What are you craving?")
```

### Flow 2 — Core Ordering Flow

```
User types prompt:
"I want butter chicken under ₹350, rating 4+ and delivery < 45 mins"
    │
    ▼
BiteWise parses intent + constraints
    │
    ▼
Claude calls Swiggy MCP → search_restaurants(query, filters)
    │
    ▼
Claude ranks results (value score = rating × (1 - price/budget))
    │
    ▼
UI shows Top 3–5 cards:
┌─────────────────────────────────────┐
│ 🍗 Hotel Spice Garden               │
│ ★ 4.4  •  ₹280  •  32 mins ETA    │
│ "Highly rated in your area"         │
│ [Order This]  [See Menu]            │
└─────────────────────────────────────┘
    │
    ▼
User taps "Order This"
    │
    ▼
Confirmation modal:
  Item | Qty | Price | Address | Pay via saved method
  [Confirm Order]
    │
    ▼
Claude calls Swiggy MCP → place_order(restaurant_id, item_id, address)
    │
    ▼
Order Placed ✓
    │
    ▼
Live order tracker (poll MCP every 30s)
  → Preparing → Picked Up → On the Way → Delivered 🎉
```

### Flow 3 — Refinement / Clarification

```
If Claude cannot confidently fulfill the prompt:
    │
    ▼
BiteWise asks a clarifying question:
"I found great options but none under ₹300 with 4.5+ rating.
 Want me to relax the budget to ₹350 or the rating to 4.0?"
    │
    ▼
User responds → agent retries with new constraints
```

---

## 8. Feature Scope — MVP

### ✅ In Scope

#### Authentication
- Login / logout via Swiggy OAuth 2.0 (PKCE)
- Persistent session (JWT, 7-day expiry)
- Delivery address fetched from Swiggy account

#### Natural Language Ordering
- Accept free-text food prompts
- Parse constraints: cuisine type, max price, min rating, max delivery time, dietary preference (veg/non-veg)
- Multi-turn clarification if prompt is ambiguous or no results match
- Display top 3–5 ranked options as cards

#### Result Cards
Each card shows:
- Restaurant name, cuisine tags
- Star rating + number of reviews
- Estimated delivery time
- Total price for the requested item
- BiteWise "Match Score" (AI-derived value rating)
- One-line AI justification ("Best value for butter chicken in your area")

#### Order Placement
- Single-tap ordering from result card
- Confirmation modal with full order summary
- Order placed via Swiggy MCP using stored OAuth token
- Success screen with order ID

#### Order Tracking
- Live status updates (polled every 30 seconds)
- Stages: Order Confirmed → Preparing → Picked Up → Delivered
- Estimated delivery countdown

#### Order History
- Last 10 orders visible in the **History tab**
- Re-order from history with one tap

#### Basic Preferences
- Veg / Non-Veg toggle (stored in profile)
- Saved delivery address(es)

---

## 9. MCP Integration Layer

The MCP integration is the brain of BiteWise. Claude acts as the orchestrator, calling Swiggy Food MCP tools as needed to fulfill a user's request.

### MCP Tools Used (Swiggy Food)

| Tool | Purpose | Called When |
|---|---|---|
| `search_restaurants` | Find restaurants by query + location | Every new prompt |
| `get_restaurant_menu` | Fetch menu items and prices | When drilling into a specific option |
| `apply_filters` | Filter by rating, price, ETA, cuisine | After initial search |
| `get_offers` | Fetch active coupons/discounts | To find best deal within budget |
| `place_order` | Submit the order | After user confirmation |
| `get_order_status` | Poll live order status | Every 30s post-order |
| `get_user_addresses` | Fetch saved delivery addresses | On login / first order |

### Agent Prompt Template

```
You are BiteWise, a food ordering assistant integrated with Swiggy.
The user has connected their Swiggy account (OAuth token available).
Their delivery address is: {address}
Their dietary preference: {veg_preference}
Their saved payment method: {payment_method}

User request: "{user_prompt}"

Instructions:
1. Parse the food type, max budget (₹), min rating, max delivery time, and dietary constraints from the prompt.
2. Call search_restaurants with the parsed query and location.
3. Apply filters (rating, price, ETA).
4. If fewer than 3 results remain, relax the least important constraint and inform the user.
5. Call get_offers to check if any discounts apply.
6. Rank results by: (rating × 0.4) + (value_for_money × 0.4) + (speed × 0.2)
7. Return the top 3–5 results as structured JSON.
8. If the user confirms an option, call place_order.
9. After placing, return the order_id and estimated delivery time.

Always be concise. Never place an order without explicit user confirmation.
```

### MCP Call Chain (Example)

```
User: "Biryani under ₹280, veg, 4.3+ rating"

Step 1: search_restaurants("veg biryani", location=user.address)
         → 47 results returned

Step 2: apply_filters(min_rating=4.3, max_price=280, diet="veg")
         → 8 results remain

Step 3: get_offers(restaurant_ids=[...8 ids...])
         → 2 restaurants have active 20% off offers

Step 4: Claude re-ranks (effective price after offer applied)
         → Top 3 selected

Step 5: [User picks #2]

Step 6: get_restaurant_menu(restaurant_id="xyz")
         → Confirms item "Veg Dum Biryani - ₹259" is available

Step 7: [User confirms in modal]

Step 8: place_order(restaurant_id, item_id, address, payment_method)
         → order_id: "SWG20260605XXXXX"

Step 9: get_order_status(order_id) → polled every 30s
```

---

## 10. API Design

All endpoints are prefixed with `/api/v1`.

### Auth Endpoints

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/auth/login` | Initiates Swiggy OAuth flow, returns redirect URL |
| `GET` | `/auth/callback` | Handles OAuth redirect, exchanges code for tokens |
| `POST` | `/auth/logout` | Clears session and revokes token |
| `GET` | `/auth/me` | Returns current authenticated user profile |

### Agent Endpoints

| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/agent/prompt` | Submit a food prompt; returns session_id + streaming results |
| `POST` | `/agent/confirm` | Confirm a selected option to trigger order placement |
| `POST` | `/agent/clarify` | Submit a clarification response in an ongoing agent session |

### Order Endpoints

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/orders` | List past orders (paginated, last 10 for MVP) |
| `GET` | `/orders/:id` | Get details of a specific order |
| `GET` | `/orders/:id/status` | Get live order status (polled by frontend) |
| `POST` | `/orders/:id/reorder` | Re-trigger a previous order prompt |

### User Endpoints

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/user/profile` | Get preferences, addresses, veg toggle |
| `PATCH` | `/user/profile` | Update preferences |

### Sample Response — `/agent/prompt`

```json
{
  "session_id": "sess_abc123",
  "status": "success",
  "parsed_intent": {
    "query": "veg biryani",
    "max_price": 280,
    "min_rating": 4.3,
    "diet": "veg",
    "max_eta_minutes": null
  },
  "results": [
    {
      "rank": 1,
      "restaurant_id": "swiggy_rst_001",
      "name": "Paradise Biryani",
      "rating": 4.5,
      "reviews": 3241,
      "item": "Veg Dum Biryani",
      "price": 259,
      "effective_price": 207,
      "offer": "20% off up to ₹80",
      "eta_minutes": 35,
      "match_score": 92,
      "ai_reason": "Top-rated veg biryani in your area with active discount"
    }
  ],
  "message": "Found 3 great options within your budget. Paradise Biryani is offering 20% off right now!"
}
```

---

## 11. Database Schema

```sql
-- Users
CREATE TABLE users (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  swiggy_id     VARCHAR(255) UNIQUE NOT NULL,
  email         VARCHAR(255),
  name          VARCHAR(255),
  diet_pref     VARCHAR(20) DEFAULT 'both', -- 'veg', 'non_veg', 'both'
  created_at    TIMESTAMP DEFAULT NOW(),
  updated_at    TIMESTAMP DEFAULT NOW()
);

-- OAuth Tokens (encrypted)
CREATE TABLE oauth_tokens (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID REFERENCES users(id) ON DELETE CASCADE,
  access_token    TEXT NOT NULL,       -- AES-256 encrypted
  refresh_token   TEXT NOT NULL,       -- AES-256 encrypted
  expires_at      TIMESTAMP NOT NULL,
  created_at      TIMESTAMP DEFAULT NOW()
);

-- Sessions
CREATE TABLE sessions (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES users(id) ON DELETE CASCADE,
  jwt_token   TEXT NOT NULL,
  expires_at  TIMESTAMP NOT NULL,
  created_at  TIMESTAMP DEFAULT NOW()
);

-- Addresses
CREATE TABLE addresses (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES users(id) ON DELETE CASCADE,
  label       VARCHAR(100),            -- 'Home', 'Work', etc.
  full_address TEXT NOT NULL,
  lat         DECIMAL(10, 8),
  lng         DECIMAL(11, 8),
  is_default  BOOLEAN DEFAULT false,
  swiggy_address_id VARCHAR(255)
);

-- Agent Sessions
CREATE TABLE agent_sessions (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID REFERENCES users(id) ON DELETE CASCADE,
  prompt          TEXT NOT NULL,
  parsed_intent   JSONB,
  results         JSONB,
  status          VARCHAR(50) DEFAULT 'active', -- 'active', 'ordered', 'cancelled'
  created_at      TIMESTAMP DEFAULT NOW()
);

-- Orders
CREATE TABLE orders (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id           UUID REFERENCES users(id) ON DELETE CASCADE,
  agent_session_id  UUID REFERENCES agent_sessions(id),
  swiggy_order_id   VARCHAR(255) UNIQUE NOT NULL,
  restaurant_name   VARCHAR(255),
  item_name         VARCHAR(255),
  total_price       DECIMAL(10, 2),
  status            VARCHAR(100),
  placed_at         TIMESTAMP DEFAULT NOW(),
  delivered_at      TIMESTAMP,
  rating            SMALLINT,            -- post-delivery feedback (1–5)
  raw_payload       JSONB                -- full Swiggy order response
);
```

---

## 12. Mobile App Design

### Tab Navigation Structure

BiteWise uses a **persistent bottom tab bar** with 3 tabs. The tab bar is always visible after login except during onboarding and active order tracking (which pushes a full-screen route on top).

```
╔══════════════════════════════════════╗
║           BiteWise                   ║  ← App bar (context-aware title)
╠══════════════════════════════════════╣
║                                      ║
║         [ Tab Content Area ]         ║
║                                      ║
╠══════════════════════════════════════╣
║   🏠 Order  │  🕐 History  │ 👤 Me   ║  ← BottomNavigationBar
╚══════════════════════════════════════╝
```

### Screen Inventory

| Screen | Tab / Route | Description |
|---|---|---|
| Splash | Pre-auth | Logo + auth state check |
| Login | Pre-auth | "Login with Swiggy" CTA |
| Onboarding (Address) | Pre-tab | Step 1 of 2 setup |
| Onboarding (Preferences) | Pre-tab | Step 2 of 2 setup |
| **Order Tab** | Tab 1 | Main prompt + results screen |
| Order Tracking | Pushed over Tab 1 | Full-screen live tracker |
| Order Confirmed | Modal sheet | Success + order ID |
| **History Tab** | Tab 2 | Past 10 orders list |
| **Profile Tab** | Tab 3 | Preferences, address, logout |
| Confirm Order | Bottom Sheet | Order confirmation before placing |

### Flutter Widget Hierarchy

```
MaterialApp (GoRouter)
├── SplashScreen
├── LoginScreen
│   └── SwiggySSOButton → flutter_appauth
├── OnboardingFlow (PageView, 2 steps)
│   ├── AddressSetupPage
│   └── DietPreferencePage
└── MainShell (Scaffold + BottomNavigationBar)
    ├── Tab 1 — OrderTab
    │   ├── PromptInputBar (TextField + IconButton)
    │   ├── IntentChipsRow (FilterChip × N, dismissible)
    │   ├── AgentThinkingIndicator (animated dots)
    │   ├── ResultsListView (ListView.builder)
    │   │   └── RestaurantCard (Card widget)
    │   │       ├── MatchScoreBadge (CustomPaint)
    │   │       ├── RestaurantInfo (name, cuisine, rating)
    │   │       ├── PriceOfferRow (price + offer badge)
    │   │       └── OrderButton (ElevatedButton)
    │   └── ClarificationBubble (AnimatedContainer)
    ├── Tab 2 — HistoryTab
    │   └── OrderHistoryListView
    │       └── OrderHistoryTile × N (ListTile + ReorderButton)
    └── Tab 3 — ProfileTab
        ├── DietToggleRow (SegmentedButton)
        ├── AddressListView
        │   └── AddressTile × N
        └── LogoutButton
```

**Pushed Routes (full-screen, over tabs):**
```
OrderTrackingScreen
    ├── StatusStepper (4-step custom painter)
    ├── ETACountdownTimer (Timer.periodic)
    └── OrderSummaryCard

ConfirmOrderBottomSheet (showModalBottomSheet)
    ├── ItemSummaryRow
    ├── AddressRow
    ├── PriceTotalRow
    └── ConfirmButton (ElevatedButton → place_order MCP call)
```

### Flutter-Specific Design Decisions

- **Platform-adaptive UI** — Use `Platform.isIOS` to switch between `CupertinoTabBar` feel and Material `BottomNavigationBar` where appropriate; `adaptive` constructors used throughout
- **Safe area handling** — All screens wrapped in `SafeArea` to respect notches, Dynamic Island, and Android gesture bars
- **Keyboard avoidance** — `resizeToAvoidBottomInset: true` on the Order tab; prompt bar animates up with keyboard
- **No offline mode** — Network errors shown via `SnackBar` with retry CTA; no local caching of results
- **Phone-only layout** — Fixed max width of 428pt (iPhone 16 Pro Max); no adaptive tablet breakpoints needed
- **Haptic feedback** — `HapticFeedback.mediumImpact()` on Order confirmation tap; light impact on tab switches
- **Accessibility** — `Semantics` widgets on all interactive elements; minimum 48×48pt touch targets throughout

### Design Principles

- **Thumb-zone first** — Prompt bar and primary CTAs are in the bottom 40% of the screen, reachable with one thumb
- **One action per screen** — Reduce cognitive load; each screen has a single primary action
- **Instant feedback** — Animated thinking indicator while agent processes; skeleton loaders on result cards
- **Constraint transparency** — Parsed filters shown as dismissible `FilterChip`s so users can verify and edit AI interpretation
- **Native feel** — Follows iOS HIG and Material 3 guidelines per platform via Flutter's adaptive widgets

---

## 13. Development Phases & Timeline

### Phase 1 — Foundation (Week 1–2)

**Goal:** Project skeleton, auth working end-to-end on device

- [ ] Initialize monorepo (`/app` Flutter + `/backend` Node.js)
- [ ] Set up Docker Compose (Node.js + PostgreSQL + Redis)
- [ ] Flutter project setup — GoRouter, Riverpod, Dio, flutter_secure_storage
- [ ] Configure deep link scheme (`bitewise://`) on iOS (Associated Domains) + Android (Intent Filter)
- [ ] Implement Swiggy OAuth 2.0 PKCE flow via `flutter_appauth`
- [ ] JWT storage in `flutter_secure_storage`; Dio interceptor for token injection
- [ ] Database schema + Prisma migrations
- [ ] Splash screen + Login screen widgets
- [ ] `GET /auth/me` + Profile tab basic layout
- [ ] GitHub Actions CI: lint + test on push

**Deliverable:** User can log in with Swiggy on a real iOS/Android device and see their name on screen.

---

### Phase 2 — Agent Core (Week 3–4)

**Goal:** Natural language → ranked results working on device

- [ ] Integrate Claude API with system prompt template
- [ ] Swiggy Food MCP client setup (backend)
- [ ] Implement `search_restaurants` + `apply_filters` MCP calls
- [ ] Implement `get_offers` MCP call + apply discount math
- [ ] Result ranking algorithm (backend)
- [ ] `POST /agent/prompt` endpoint with streaming support
- [ ] `PromptInputBar` widget (TextField + keyboard handling + SafeArea)
- [ ] `IntentChipsRow` widget (dismissible FilterChip row)
- [ ] `AgentThinkingIndicator` widget (animated dots)
- [ ] `RestaurantCard` widget with `MatchScoreBadge`
- [ ] `ResultsListView` (ListView.builder + skeleton loading state)
- [ ] Riverpod providers: `agentSessionProvider`, `resultsProvider`

**Deliverable:** User can type a food prompt and see ranked restaurant cards on their phone.

---

### Phase 3 — Order Placement (Week 5)

**Goal:** Full order flow working on device

- [ ] `get_restaurant_menu` MCP call to validate item availability
- [ ] `ConfirmOrderBottomSheet` widget (`showModalBottomSheet` with drag-to-dismiss)
- [ ] `place_order` MCP call
- [ ] `POST /agent/confirm` endpoint with idempotency key
- [ ] Order record creation in DB
- [ ] `OrderConfirmedScreen` (success state + order ID + haptic feedback)
- [ ] Haptics on order confirmation (`HapticFeedback.mediumImpact`)

**Deliverable:** User can place a real Swiggy order through BiteWise on their phone.

---

### Phase 4 — Order Tracking & History (Week 6)

**Goal:** Post-order experience complete

- [ ] `get_order_status` MCP polling (30s via `Timer.periodic`)
- [ ] `StatusStepper` widget (4-stage custom painter)
- [ ] `ETACountdownTimer` widget
- [ ] `OrderTrackingScreen` pushed over tab bar (full-screen route)
- [ ] FCM push notification for key status changes (Picked Up, Delivered)
- [ ] History tab — `OrderHistoryListView` + `OrderHistoryTile`
- [ ] Re-order flow (pre-fills prompt bar with previous query)
- [ ] Multi-turn clarification (`ClarificationBubble` widget on Order tab)

**Deliverable:** Complete end-to-end experience from prompt to delivery tracking.

---

### Phase 5 — Polish & Pilot (Week 7–8)

**Goal:** Production-ready for 50-user pilot via TestFlight + Firebase App Distribution

- [ ] Error handling (MCP failures, token expiry, no results → SnackBar + retry)
- [ ] Dio token auto-refresh interceptor
- [ ] Sentry Flutter SDK integration (crashes + performance)
- [ ] Rate limiting (per user: 20 prompts/hour, enforced backend)
- [ ] Accessibility audit (`Semantics` labels, 48pt touch targets, contrast check)
- [ ] Onboarding flow polish (address + diet preference, skip option)
- [ ] Post-order feedback (thumbs up/down `BottomSheet`)
- [ ] iOS: configure `Info.plist` permissions (Location for address, notifications)
- [ ] Android: configure `AndroidManifest.xml` permissions + ProGuard rules
- [ ] GitHub Actions: build + sign IPA → upload to TestFlight; build APK → Firebase App Distribution
- [ ] Soft launch to 50 testers (iOS via TestFlight invite, Android via Firebase invite link)

**Deliverable:** Stable pilot on real devices with real users.

---

### Timeline Summary

```
Week 1–2  ████████░░░░░░░░  Foundation & Auth
Week 3–4  ░░░░████████░░░░  Agent Core & MCP
Week 5    ░░░░░░░░████░░░░  Order Placement
Week 6    ░░░░░░░░░░░░████  Tracking & History
Week 7–8  ░░░░░░░░░░░░░░██  Polish & Pilot
```

---

## 14. Out of Scope for MVP

The following features are intentionally excluded from the MVP to maintain focus. They are candidates for Phase 2.

| Feature | Rationale |
|---|---|
| Swiggy Instamart integration | Phase 2 — grocery is a separate use case |
| Swiggy Dineout integration | Phase 3 — dine-in requires different UX |
| Group ordering | Complexity; low priority for MVP |
| Scheduled orders | Requires additional Swiggy API support |
| Custom meal plans | Needs nutritional data beyond Swiggy's API |
| Web app / PWA | Mobile-native is the MVP form factor |
| Tablet / iPad layout | Phone-only for MVP; adaptive layouts deferred |
| App Store & Play Store public release | Pilot via TestFlight + Firebase Distribution first |
| Social features (share orders) | Not core to value proposition |
| Payment method management | Deferred to Swiggy's own UI for MVP |
| Multi-language support | English-first for pilot |
| Advanced analytics dashboard | Not needed until post-pilot |

---

## 15. Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Swiggy MCP server rate limits | Medium | High | Redis-based request throttling; cache restaurant search results for 2 min |
| OAuth token expiry mid-flow | Medium | High | Proactive token refresh via Dio interceptor; graceful re-login prompt |
| MCP tool call failures (timeouts) | Medium | Medium | Retry with exponential backoff (max 3 retries); friendly `SnackBar` error |
| No results matching user constraints | High | Medium | Multi-turn clarification; suggest relaxed constraints automatically |
| Order placement failures | Low | Very High | Idempotency key on `place_order`; rollback DB record if Swiggy returns error |
| Claude misparses user intent | Medium | Medium | Show parsed `IntentChipsRow` for user to verify before search executes |
| Token exfiltration on device | Low | Very High | `flutter_secure_storage` (Keychain / EncryptedSharedPrefs); no tokens in logs or Dart code |
| App Store / Play Store review delays | Medium | Medium | Submit early; use TestFlight + Firebase App Distribution for pilot to avoid store dependency |
| Deep link misconfiguration (OAuth redirect fails) | Medium | High | Test `bitewise://` scheme on both platforms in Phase 1; add Universal/App Link fallback |
| iOS background polling killed by OS | Medium | Medium | Use FCM push for order status changes instead of relying solely on `Timer.periodic` |
| Low pilot adoption | Medium | Medium | Recruit 50 testers via community; clear TestFlight/Firebase invite flow + onboarding walkthrough |

---

## Appendix

### Environment Variables

```env
# Backend
DATABASE_URL=postgresql://...
REDIS_URL=redis://...
JWT_SECRET=...
ENCRYPTION_KEY=...
ANTHROPIC_API_KEY=...

# Swiggy OAuth
SWIGGY_CLIENT_ID=...
SWIGGY_CLIENT_SECRET=...
SWIGGY_OAUTH_URL=https://oauth.swiggy.com
SWIGGY_REDIRECT_URI=bitewise://auth/callback

# Swiggy MCP
SWIGGY_MCP_SERVER_URL=https://mcp.swiggy.com/food/sse

# Firebase (Push Notifications)
FIREBASE_PROJECT_ID=...
FIREBASE_SERVER_KEY=...
```

```dart
// Flutter — lib/config/env.dart (loaded via flutter_dotenv)
// .env file at project root, NOT committed to git

API_BASE_URL=https://api.bitewise.app/api/v1        // prod
API_BASE_URL=http://10.0.2.2:8080/api/v1            // Android emulator dev
API_BASE_URL=http://localhost:8080/api/v1            // iOS simulator dev

SWIGGY_CLIENT_ID=...
SWIGGY_OAUTH_URL=https://oauth.swiggy.com
SWIGGY_REDIRECT_URI=bitewise://auth/callback

SENTRY_DSN=...
```

### Repository Structure

```
bitewise/
├── app/                          ← Flutter project root
│   ├── lib/
│   │   ├── main.dart
│   │   ├── config/
│   │   │   ├── env.dart          ← flutter_dotenv loader
│   │   │   └── router.dart       ← GoRouter config (tabs + push routes)
│   │   ├── features/
│   │   │   ├── auth/
│   │   │   │   ├── login_screen.dart
│   │   │   │   └── auth_provider.dart
│   │   │   ├── onboarding/
│   │   │   │   ├── address_page.dart
│   │   │   │   └── preferences_page.dart
│   │   │   ├── order/
│   │   │   │   ├── order_tab.dart
│   │   │   │   ├── prompt_input_bar.dart
│   │   │   │   ├── intent_chips_row.dart
│   │   │   │   ├── restaurant_card.dart
│   │   │   │   ├── confirm_order_sheet.dart
│   │   │   │   └── order_provider.dart
│   │   │   ├── tracking/
│   │   │   │   ├── order_tracking_screen.dart
│   │   │   │   └── status_stepper.dart
│   │   │   ├── history/
│   │   │   │   └── history_tab.dart
│   │   │   └── profile/
│   │   │       └── profile_tab.dart
│   │   ├── shared/
│   │   │   ├── widgets/
│   │   │   └── services/
│   │   │       ├── api_service.dart  ← Dio client + interceptors
│   │   │       └── storage_service.dart ← flutter_secure_storage wrapper
│   ├── ios/
│   │   └── Runner/
│   │       ├── Info.plist            ← deep link scheme, permissions
│   │       └── Runner.entitlements   ← Associated Domains
│   ├── android/
│   │   └── app/src/main/
│   │       └── AndroidManifest.xml   ← Intent filter for bitewise://
│   ├── pubspec.yaml
│   └── .env                          ← gitignored
├── backend/
│   ├── src/
│   │   ├── routes/
│   │   ├── services/
│   │   │   ├── agentService.js
│   │   │   ├── mcpService.js
│   │   │   └── authService.js
│   │   ├── middleware/
│   │   ├── db/
│   │   │   └── prisma/
│   │   └── utils/
│   └── package.json
├── .github/
│   └── workflows/
│       ├── flutter_ci.yml            ← lint, test, build IPA + APK
│       └── backend_ci.yml            ← lint, test, deploy
├── docker-compose.yml
├── .env.example
└── README.md
```

---

*BiteWise MVP Plan — v1.1 · iOS & Android · Flutter · Confidential · June 2026*
