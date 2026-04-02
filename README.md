# Factur-Simple

French B2B invoicing SaaS that generates Factur-X compliant invoices (EN 16931 + French FNFE-MPE rules). Every invoice is a PDF/A-3b file with an embedded CII XML — the format required by French tax authorities starting 2026.

**Stack:** Next.js 16 · TypeScript (strict) · Tailwind · shadcn/ui · Supabase (auth + PostgreSQL + storage) · pdf-lib · xmlbuilder2 · Zod · Vitest

**Everything runs in Docker. Nothing installs on your machine.**

---

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) running
- A [Supabase](https://supabase.com) project (free tier works — pick EU region)
- `make` (comes with macOS Xcode CLI tools: `xcode-select --install`)

---

## Setup

### 1. Configure environment

```bash
cp .env.example .env.local
```

Open `.env.local` and fill in the four values from your Supabase project:

| Variable | Where to find it |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Project Settings → API → Project URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Project Settings → API → anon public key |
| `SUPABASE_SERVICE_ROLE_KEY` | Project Settings → API → service_role key |
| `DATABASE_URL` | Project Settings → Database → Connection string (URI) |

### 2. Apply database migrations

```bash
make db-migrate
```

This runs all SQL files in `supabase/migrations/` against your Supabase database via `psql` inside Docker. No Supabase CLI needed.

Expected output:
```
Applying migrations...
  → supabase/migrations/001_initial_schema.sql
Done.
```

### 3. Start the dev server

```bash
make dev
```

Open [http://localhost:3000](http://localhost:3000). You'll be redirected to the login page.

---

## Available commands

```bash
make dev              # Start dev server (docker compose up)
make stop             # Stop all containers

make db-migrate       # Apply all SQL migrations to Supabase
make db-status        # List tables and schemas in your DB
make db-console       # Open interactive psql session

make test             # Run Vitest test suite
make test-watch       # Run tests in watch mode (interactive)
make test-coverage    # Run tests with coverage report

make build            # Production build
make typecheck        # TypeScript type check (no emit)
```

---

## Project structure

```
├── src/
│   ├── app/
│   │   ├── (auth)/
│   │   │   ├── login/         # Login page
│   │   │   └── signup/        # Signup page
│   │   └── (dashboard)/
│   │       ├── layout.tsx     # Protected sidebar shell
│   │       └── dashboard/    # Dashboard stub
│   ├── lib/
│   │   ├── supabase/
│   │   │   ├── client.ts      # Browser Supabase client
│   │   │   └── server.ts      # Server + service-role clients
│   │   └── facturx/           # Compliance engine (Phase 1 WIP)
│   └── middleware.ts           # Route protection
├── supabase/
│   └── migrations/
│       └── 001_initial_schema.sql   # Full DB schema with RLS
├── tests/
│   └── facturx/               # Compliance engine tests (Phase 1 WIP)
├── Makefile                   # All dev commands
└── docker-compose.yml         # Dev server
```

---

## Database schema

Six tables, all with Row Level Security — users can only access their own data:

| Table | Purpose |
|---|---|
| `profiles` | Seller company data (SIRET, VAT, address, bank) |
| `clients` | Buyer/customer records |
| `products` | Product/service catalog |
| `invoices` | Invoice headers with status lifecycle |
| `line_items` | Invoice lines with EN 16931 VAT categories |
| `audit_log` | Immutable compliance audit trail |

---

## What's coming (Phase 1 compliance engine)

The `src/lib/facturx/` module is being built with full TDD coverage:

- **Zod schemas** — type-safe invoice data validation
- **Business rules** — EN 16931 BR-* rules + French FNFE-MPE FR-* rules
- **CII XML builder** — Cross Industry Invoice XML per EN 16931
- **PDF/A-3b builder** — ISO 19005-3 compliant PDF with XMP metadata
- **XML embedder** — Embeds `factur-x.xml` into PDF with `AFRelationship=Alternative`

Every invoice is validated against all rules before a PDF is generated. Validation errors are mapped to French plain-language messages.

---

## Auth flow

1. `POST /signup` → creates Supabase auth user → redirects to `/settings` (profile setup)
2. `POST /login` → signs in → redirects to `/dashboard`
3. All `/dashboard/*`, `/invoices/*`, `/clients/*`, `/products/*`, `/settings` routes are protected by middleware
4. Unauthenticated requests redirect to `/login`
