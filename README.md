# 🍽️ BiteWise

> One prompt. The perfect meal.

**BiteWise** is an AI-powered food ordering agent that converts a single natural language prompt into a placed Swiggy order — automatically surfacing the best restaurant options based on your preferences, budget, rating requirements, and dietary constraints.

## Architecture

```
bitewise/
├── app/                    ← Flutter mobile app (iOS & Android)
├── backend/                ← Node.js API (Express + Prisma)
├── docker-compose.yml      ← Local dev services (PostgreSQL + Redis)
└── .github/workflows/      ← CI/CD pipelines
```

## Tech Stack

| Layer | Technology |
|---|---|
| Mobile | Flutter 3.x (Dart) · Riverpod · GoRouter · Dio |
| Backend | Node.js 20 · Express · Prisma |
| AI Agent | Google Gemini API |
| Database | PostgreSQL (Supabase) |
| Cache | Redis |
| Food API | Swiggy MCP (currently stubbed) |

## Getting Started

### Prerequisites

- Node.js 20+
- Flutter 3.x
- Docker & Docker Compose (for local PostgreSQL + Redis)

### Backend Setup

```bash
# 1. Install dependencies
cd backend && npm install

# 2. Copy env template and fill in values
cp ../.env.example .env
# Edit .env with your secrets

# 3. Start database services
docker compose up postgres redis -d

# 4. Run database migrations
npx prisma migrate dev

# 5. Start the API server
npm run dev
```

The API will be available at `http://localhost:8080`.

### Flutter App Setup

```bash
# 1. Install dependencies
cd app && flutter pub get

# 2. Create .env file
echo "API_BASE_URL=http://localhost:8080/api/v1" > .env

# 3. Run the app
flutter run
```

### Full Stack (Docker)

```bash
# Start everything
docker compose up

# The API runs on port 8080
# PostgreSQL on port 5432
# Redis on port 6379
```

## API Endpoints

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/auth/login` | Initiate Swiggy OAuth |
| `POST` | `/auth/callback` | OAuth callback |
| `POST` | `/auth/logout` | Logout |
| `GET` | `/auth/me` | Current user profile |
| `POST` | `/agent/prompt` | Submit food prompt |
| `POST` | `/agent/clarify` | Clarification response |
| `POST` | `/agent/confirm` | Confirm & place order |
| `GET` | `/orders` | Order history |
| `GET` | `/orders/:id/status` | Live order status |

## Development Status

- [x] Backend API (Express + Prisma)
- [x] Auth flow (stubbed OAuth + JWT)
- [x] AI Agent (Gemini API)
- [x] MCP integration (stubbed)
- [ ] Flutter mobile app
- [ ] Order tracking
- [ ] Push notifications

## License

Private — Confidential
