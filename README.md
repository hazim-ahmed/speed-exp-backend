# Speed Exp — Contracting Cash Custody, Vouchers & Project P&L System

A full-stack financial management platform for contracting companies, built with **Flutter** (frontend) and **Node.js / TypeScript / Express / PostgreSQL / Redis** (backend). Designed for managing cash custody, daily accounting vouchers, bank accounts, cheques, contractor accounts, and real-time project Profit & Loss (P&L) reporting.

---

## Key Features

- **Cash Custody & Daily Vouchers**: Track custody advances, disbursements, backdated entries, and daily journal vouchers.
- **Banks & Cheques Management**: Manage bank balances, incoming/outgoing cheques, and reconciliation.
- **Contractor Accounts**: Dedicated ledger for contractor payments, dues, and statements.
- **Project P&L & Financial Reports**: Real-time Profit & Loss per project with PDF printing (Puppeteer) and Excel export (ExcelJS).
- **Role-Based Access & Security**: JWT authentication, `bcryptjs` password hashing, `helmet`, and Zod request validation.
- **Caching & Performance**: Redis caching (`ioredis`) for fast report generation.
- **API Documentation**: Built-in OpenAPI / Swagger UI.

---

## Tech Stack

### Backend (`backend/`)
- **Runtime**: Node.js (>= 20.11) + TypeScript
- **Framework**: Express 5
- **Database**: PostgreSQL + Sequelize ORM + Umzug migrations
- **Cache**: Redis (`ioredis`)
- **Validation & Docs**: Zod, Swagger UI (`swagger-ui-express`)
- **Exports**: Puppeteer Core (PDF), ExcelJS (XLSX)
- **Testing**: Vitest + Supertest

### Frontend (`lib/`)
- **Framework**: Flutter (Dart)
- **Platforms**: Android, iOS, Web

---

## Getting Started

### 1. Backend Setup

```bash
cd backend
npm install
cp .env.example .env
# Configure DATABASE_URL, JWT_SECRET, and REDIS_URL in .env
npm run migrate
npm run seed:admin
npm run dev
```

### 2. Flutter App Setup

```bash
flutter pub get
flutter run
```

---

## Deployment (Render)

The `backend/` directory includes a `Dockerfile` and `package.json` scripts (`npm run build`, `npm start`) ready for deployment on **Render** or Docker-based hosting.

---

## Keywords

Contracting accounting system, cash custody management, project P&L, daily vouchers, Flutter accounting app, Node.js TypeScript PostgreSQL backend, Express Sequelize API.
