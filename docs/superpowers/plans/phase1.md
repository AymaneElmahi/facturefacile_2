# Phase 1: Foundation + Compliance Engine — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Scaffold the Next.js 14 project, apply the Supabase schema, wire up auth, and build + fully test the `src/lib/facturx/` compliance engine (Zod types → business rules → CII XML → PDF/A-3b → XML embedding).

**Architecture:** Greenfield Next.js 14 App Router project. The compliance engine is pure TypeScript with no framework dependencies — it lives entirely in `src/lib/facturx/` and is tested with Vitest before any UI is built on top of it. Auth is Supabase email+password with middleware-protected routes.

**Tech Stack:** Next.js 14, TypeScript strict, Tailwind, shadcn/ui, Supabase (auth + PostgreSQL + storage), pdf-lib, xmlbuilder2, Zod, Vitest

---

## File Map

```
factur-simple/
├── .env.example
├── .env.local                          (gitignored — created manually)
├── next.config.ts
├── vitest.config.ts
├── supabase/
│   └── migrations/
│       └── 001_initial_schema.sql
├── src/
│   ├── middleware.ts
│   ├── app/
│   │   ├── layout.tsx
│   │   ├── page.tsx
│   │   ├── (auth)/
│   │   │   ├── login/page.tsx
│   │   │   └── signup/page.tsx
│   │   └── (dashboard)/
│   │       ├── layout.tsx
│   │       └── dashboard/page.tsx
│   └── lib/
│       ├── supabase/
│       │   ├── client.ts
│       │   └── server.ts
│       └── facturx/
│           ├── index.ts
│           ├── types.ts
│           ├── vat.ts
│           ├── constants/
│           │   ├── vat-rates.ts
│           │   ├── unit-codes.ts
│           │   └── namespaces.ts
│           ├── rules/
│           │   ├── br-rules.ts
│           │   ├── fr-rules.ts
│           │   └── index.ts
│           ├── builder/
│           │   ├── xml.builder.ts
│           │   ├── pdf.builder.ts
│           │   └── embed.ts
│           └── validation/
│               └── errors.ts
└── tests/
    └── facturx/
        ├── fixtures/
        │   └── valid-invoice.json
        ├── types.test.ts
        ├── vat.test.ts
        ├── rules.test.ts
        ├── xml.builder.test.ts
        ├── pdf.builder.test.ts
        ├── embed.test.ts
        └── index.test.ts
```

---

## Task 1: Project Scaffold

**Files:**
- Create: `next.config.ts`
- Create: `vitest.config.ts`
- Create: `.env.example`

- [ ] **Step 1: Bootstrap Next.js app**

```bash
cd /Users/aymane/workspace/facturefacile_2
npx create-next-app@latest . --typescript --tailwind --app --no-src-dir --import-alias "@/*" --yes
```

Wait — we want `src/` directory. Re-run with:

```bash
npx create-next-app@latest . --typescript --tailwind --app --src-dir --import-alias "@/*" --yes
```

Expected: project scaffolded in current directory.

- [ ] **Step 2: Install dependencies**

```bash
npm install @supabase/supabase-js @supabase/ssr pdf-lib xmlbuilder2 zod
npm install -D supabase vitest @vitest/coverage-v8
```

Expected: no peer dependency errors.

- [ ] **Step 3: Install shadcn/ui and required components**

```bash
npx shadcn@latest init --yes
npx shadcn@latest add button input label card table badge separator
```

Expected: `src/components/ui/` populated.

- [ ] **Step 4: Configure `next.config.ts`**

```typescript
import type { NextConfig } from 'next'

const nextConfig: NextConfig = {
  serverExternalPackages: ['pdf-lib', 'xmlbuilder2'],
}

export default nextConfig
```

> Note: if Next.js 14 (not 15), use `serverComponentsExternalPackages` instead of `serverExternalPackages`.

- [ ] **Step 5: Configure `vitest.config.ts`**

```typescript
import { defineConfig } from 'vitest/config'
import path from 'path'

export default defineConfig({
  test: {
    environment: 'node',
    globals: true,
    include: ['tests/**/*.test.ts'],
    coverage: {
      provider: 'v8',
      include: ['src/lib/facturx/**'],
      reporter: ['text', 'lcov'],
    },
  },
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './src'),
    },
  },
})
```

- [ ] **Step 6: Add test scripts to `package.json`**

Open `package.json` and ensure `scripts` contains:

```json
"test": "vitest run",
"test:watch": "vitest",
"test:coverage": "vitest run --coverage"
```

- [ ] **Step 7: Create `.env.example`**

```bash
NEXT_PUBLIC_SUPABASE_URL=https://your-project.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=your-anon-key
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
BREVO_API_KEY=your-brevo-api-key
```

- [ ] **Step 8: Verify dev server starts**

```bash
npm run dev
```

Expected: server starts on http://localhost:3000 with no errors. Kill with Ctrl+C.

- [ ] **Step 9: Commit**

```bash
git add -A
git commit -m "feat: scaffold Next.js 14 project with Supabase, pdf-lib, Vitest"
```

---

## Task 2: Supabase Database Migration

**Files:**
- Create: `supabase/migrations/001_initial_schema.sql`

- [ ] **Step 1: Initialize Supabase CLI**

```bash
npx supabase init
```

Expected: `supabase/` directory created with `config.toml`.

- [ ] **Step 2: Write migration file**

Create `supabase/migrations/001_initial_schema.sql`:

```sql
-- Enable UUID extension
create extension if not exists "uuid-ossp";

-- ── PROFILES ────────────────────────────────────────────────────
create table profiles (
  id                    uuid primary key references auth.users(id) on delete cascade,
  denomination_sociale  text        not null,
  forme_juridique       text        not null,
  siret                 char(14)    not null unique,
  siren                 char(9)     generated always as (left(siret, 9)) stored,
  tva_intracom          text,
  code_naf              char(5)     not null,
  rcs_ville             text,
  rcs_numero            text,
  adresse_ligne1        text        not null,
  adresse_ligne2        text,
  code_postal           char(5)     not null,
  ville                 text        not null,
  pays                  char(2)     not null default 'FR',
  iban                  text,
  bic                   text,
  invoice_prefix        text        not null default 'FAC',
  next_invoice_number   integer     not null default 1,
  default_payment_days  integer     not null default 30,
  logo_url              text,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

alter table profiles enable row level security;
create policy "profiles: owner only"
  on profiles for all using (auth.uid() = id);

-- ── CLIENTS ─────────────────────────────────────────────────────
create table clients (
  id                    uuid primary key default uuid_generate_v4(),
  owner_id              uuid not null references profiles(id) on delete cascade,
  denomination_sociale  text        not null,
  siret                 char(14),
  tva_intracom          text,
  forme_juridique       text,
  email                 text,
  telephone             text,
  contact_nom           text,
  adresse_ligne1        text        not null,
  adresse_ligne2        text,
  code_postal           text        not null,
  ville                 text        not null,
  pays                  char(2)     not null default 'FR',
  default_payment_days  integer,
  notes                 text,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

alter table clients enable row level security;
create policy "clients: owner only"
  on clients for all using (auth.uid() = owner_id);
create index clients_owner_id_idx on clients(owner_id);

-- ── PRODUCTS ────────────────────────────────────────────────────
create table products (
  id                    uuid primary key default uuid_generate_v4(),
  owner_id              uuid not null references profiles(id) on delete cascade,
  designation           text          not null,
  description           text,
  reference             text,
  prix_unitaire_ht      numeric(12,4) not null,
  unite                 text          not null default 'UNITE',
  taux_tva              numeric(4,2)  not null default 20.00,
  actif                 boolean       not null default true,
  created_at            timestamptz   not null default now(),
  updated_at            timestamptz   not null default now()
);

alter table products enable row level security;
create policy "products: owner only"
  on products for all using (auth.uid() = owner_id);

-- ── INVOICES ────────────────────────────────────────────────────
create type invoice_status as enum (
  'DRAFT', 'GENERATED', 'SENT', 'PAID', 'CANCELLED'
);

create table invoices (
  id                    uuid primary key default uuid_generate_v4(),
  owner_id              uuid not null references profiles(id) on delete restrict,
  client_id             uuid not null references clients(id) on delete restrict,
  numero                text          not null,
  date_emission         date          not null default current_date,
  date_echeance         date          not null,
  status                invoice_status not null default 'DRAFT',
  facturx_profile       text          not null default 'EN16931',
  total_ht              numeric(12,2) not null default 0,
  total_tva             numeric(12,2) not null default 0,
  total_ttc             numeric(12,2) not null default 0,
  montant_du            numeric(12,2) not null default 0,
  devise                char(3)       not null default 'EUR',
  objet                 text,
  notes                 text,
  conditions_paiement   text,
  mode_paiement         text          default 'VIREMENT',
  pdf_storage_path      text,
  pdf_generated_at      timestamptz,
  seller_snapshot       jsonb,
  created_at            timestamptz   not null default now(),
  updated_at            timestamptz   not null default now(),
  unique(owner_id, numero)
);

alter table invoices enable row level security;
create policy "invoices: owner only"
  on invoices for all using (auth.uid() = owner_id);
create index invoices_owner_id_idx on invoices(owner_id);
create index invoices_client_id_idx on invoices(client_id);
create index invoices_status_idx on invoices(status);

-- ── LINE ITEMS ───────────────────────────────────────────────────
create table line_items (
  id                    uuid primary key default uuid_generate_v4(),
  invoice_id            uuid not null references invoices(id) on delete cascade,
  owner_id              uuid not null references profiles(id) on delete restrict,
  position              integer       not null,
  designation           text          not null,
  description           text,
  reference             text,
  quantite              numeric(12,4) not null,
  unite                 text          not null default 'UNITE',
  prix_unitaire_ht      numeric(12,4) not null,
  taux_tva              numeric(4,2)  not null,
  categorie_tva         text          not null default 'S',
  total_ht              numeric(12,2) not null,
  montant_tva           numeric(12,2) not null,
  total_ttc             numeric(12,2) not null,
  created_at            timestamptz   not null default now()
);

alter table line_items enable row level security;
create policy "line_items: owner only"
  on line_items for all using (auth.uid() = owner_id);
create index line_items_invoice_id_idx on line_items(invoice_id);

-- ── AUDIT LOG ────────────────────────────────────────────────────
create table audit_log (
  id                    uuid primary key default uuid_generate_v4(),
  owner_id              uuid not null references profiles(id) on delete restrict,
  invoice_id            uuid references invoices(id) on delete restrict,
  action                text not null,
  metadata              jsonb,
  ip_address            inet,
  user_agent            text,
  created_at            timestamptz not null default now()
);

alter table audit_log enable row level security;
create policy "audit_log: owner read only"
  on audit_log for select using (auth.uid() = owner_id);

-- ── TRIGGERS ─────────────────────────────────────────────────────
create or replace function set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_updated_at  before update on profiles  for each row execute function set_updated_at();
create trigger clients_updated_at   before update on clients   for each row execute function set_updated_at();
create trigger products_updated_at  before update on products  for each row execute function set_updated_at();
create trigger invoices_updated_at  before update on invoices  for each row execute function set_updated_at();
```

- [ ] **Step 3: Start local Supabase and apply migration**

```bash
npx supabase start
npx supabase db push
```

Expected output includes: `Applying migration 001_initial_schema.sql` and `Done`.

- [ ] **Step 4: Verify tables exist**

```bash
npx supabase db diff
```

Expected: no diff (migration fully applied).

- [ ] **Step 5: Copy local credentials to `.env.local`**

```bash
npx supabase status
```

Copy `API URL` → `NEXT_PUBLIC_SUPABASE_URL` and `anon key` → `NEXT_PUBLIC_SUPABASE_ANON_KEY` and `service_role key` → `SUPABASE_SERVICE_ROLE_KEY` into `.env.local`.

- [ ] **Step 6: Commit**

```bash
git add supabase/
git commit -m "feat: add Supabase migration — full schema with RLS"
```

---

## Task 3: Supabase Clients

**Files:**
- Create: `src/lib/supabase/client.ts`
- Create: `src/lib/supabase/server.ts`

- [ ] **Step 1: Write browser client**

Create `src/lib/supabase/client.ts`:

```typescript
import { createBrowserClient } from '@supabase/ssr'

export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
  )
}
```

- [ ] **Step 2: Write server client**

Create `src/lib/supabase/server.ts`:

```typescript
import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'

export async function createClient() {
  const cookieStore = await cookies()

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll()
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options),
            )
          } catch {
            // Called from a Server Component — cookie mutation ignored
          }
        },
      },
    },
  )
}

export async function createServiceClient() {
  const cookieStore = await cookies()

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    {
      cookies: {
        getAll() { return cookieStore.getAll() },
        setAll() {},
      },
    },
  )
}
```

- [ ] **Step 3: Commit**

```bash
git add src/lib/supabase/
git commit -m "feat: add Supabase browser and server clients"
```

---

## Task 4: Auth Middleware + App Shell

**Files:**
- Create: `src/middleware.ts`
- Create: `src/app/layout.tsx`
- Create: `src/app/page.tsx`
- Create: `src/app/(auth)/login/page.tsx`
- Create: `src/app/(auth)/signup/page.tsx`
- Create: `src/app/(dashboard)/layout.tsx`
- Create: `src/app/(dashboard)/dashboard/page.tsx`

- [ ] **Step 1: Write middleware**

Create `src/middleware.ts`:

```typescript
import { createServerClient } from '@supabase/ssr'
import { NextResponse, type NextRequest } from 'next/server'

export async function middleware(request: NextRequest) {
  let supabaseResponse = NextResponse.next({ request })

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll()
        },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) =>
            request.cookies.set(name, value),
          )
          supabaseResponse = NextResponse.next({ request })
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options),
          )
        },
      },
    },
  )

  const { data: { user } } = await supabase.auth.getUser()

  const path = request.nextUrl.pathname
  const isAuthRoute = path.startsWith('/login') || path.startsWith('/signup')
  const isDashboardRoute = path.startsWith('/dashboard') ||
    path.startsWith('/invoices') ||
    path.startsWith('/clients') ||
    path.startsWith('/products') ||
    path.startsWith('/settings')

  if (!user && isDashboardRoute) {
    return NextResponse.redirect(new URL('/login', request.url))
  }

  if (user && isAuthRoute) {
    return NextResponse.redirect(new URL('/dashboard', request.url))
  }

  return supabaseResponse
}

export const config = {
  matcher: [
    '/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)',
  ],
}
```

- [ ] **Step 2: Write root layout**

Replace `src/app/layout.tsx`:

```typescript
import type { Metadata } from 'next'
import { Inter } from 'next/font/google'
import './globals.css'

const inter = Inter({ subsets: ['latin'] })

export const metadata: Metadata = {
  title: 'Factur-Simple',
  description: 'Facturation Factur-X conforme pour les TPE françaises',
}

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="fr">
      <body className={inter.className}>{children}</body>
    </html>
  )
}
```

- [ ] **Step 3: Write root page (redirect)**

Replace `src/app/page.tsx`:

```typescript
import { redirect } from 'next/navigation'
import { createClient } from '@/lib/supabase/server'

export default async function RootPage() {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  redirect(user ? '/dashboard' : '/login')
}
```

- [ ] **Step 4: Write login page**

Create `src/app/(auth)/login/page.tsx`:

```typescript
'use client'
import { useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase/client'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'

export default function LoginPage() {
  const router = useRouter()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)
    const supabase = createClient()
    const { error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) {
      setError('Email ou mot de passe incorrect.')
      setLoading(false)
    } else {
      router.push('/dashboard')
      router.refresh()
    }
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-gray-50">
      <div className="w-full max-w-sm p-8 bg-white rounded-xl shadow-sm border">
        <h1 className="text-2xl font-semibold mb-1">Connexion</h1>
        <p className="text-sm text-gray-500 mb-6">Accédez à votre espace facturation</p>
        <form onSubmit={handleSubmit} className="space-y-4">
          <div className="space-y-1">
            <Label htmlFor="email">Email</Label>
            <Input
              id="email"
              type="email"
              value={email}
              onChange={e => setEmail(e.target.value)}
              required
              autoComplete="email"
            />
          </div>
          <div className="space-y-1">
            <Label htmlFor="password">Mot de passe</Label>
            <Input
              id="password"
              type="password"
              value={password}
              onChange={e => setPassword(e.target.value)}
              required
              autoComplete="current-password"
            />
          </div>
          {error && <p className="text-sm text-red-600">{error}</p>}
          <Button type="submit" className="w-full" disabled={loading}>
            {loading ? 'Connexion…' : 'Se connecter'}
          </Button>
        </form>
        <p className="mt-4 text-sm text-center text-gray-500">
          Pas encore de compte ?{' '}
          <Link href="/signup" className="text-blue-600 hover:underline">
            S&apos;inscrire
          </Link>
        </p>
      </div>
    </div>
  )
}
```

- [ ] **Step 5: Write signup page**

Create `src/app/(auth)/signup/page.tsx`:

```typescript
'use client'
import { useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase/client'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'

export default function SignupPage() {
  const router = useRouter()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (password.length < 8) {
      setError('Le mot de passe doit contenir au moins 8 caractères.')
      return
    }
    setLoading(true)
    setError(null)
    const supabase = createClient()
    const { error } = await supabase.auth.signUp({ email, password })
    if (error) {
      setError(error.message)
      setLoading(false)
    } else {
      router.push('/settings')
      router.refresh()
    }
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-gray-50">
      <div className="w-full max-w-sm p-8 bg-white rounded-xl shadow-sm border">
        <h1 className="text-2xl font-semibold mb-1">Créer un compte</h1>
        <p className="text-sm text-gray-500 mb-6">Commencez à facturer en conformité</p>
        <form onSubmit={handleSubmit} className="space-y-4">
          <div className="space-y-1">
            <Label htmlFor="email">Email</Label>
            <Input
              id="email"
              type="email"
              value={email}
              onChange={e => setEmail(e.target.value)}
              required
              autoComplete="email"
            />
          </div>
          <div className="space-y-1">
            <Label htmlFor="password">Mot de passe</Label>
            <Input
              id="password"
              type="password"
              value={password}
              onChange={e => setPassword(e.target.value)}
              required
              autoComplete="new-password"
            />
          </div>
          {error && <p className="text-sm text-red-600">{error}</p>}
          <Button type="submit" className="w-full" disabled={loading}>
            {loading ? 'Création…' : 'Créer mon compte'}
          </Button>
        </form>
        <p className="mt-4 text-sm text-center text-gray-500">
          Déjà un compte ?{' '}
          <Link href="/login" className="text-blue-600 hover:underline">
            Se connecter
          </Link>
        </p>
      </div>
    </div>
  )
}
```

- [ ] **Step 6: Write dashboard layout**

Create `src/app/(dashboard)/layout.tsx`:

```typescript
import { redirect } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase/server'

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  return (
    <div className="flex min-h-screen bg-gray-50">
      <aside className="w-56 bg-white border-r flex flex-col p-4 shrink-0">
        <div className="text-lg font-bold text-blue-700 mb-8">Factur-Simple</div>
        <nav className="space-y-1 flex-1 text-sm">
          <Link href="/dashboard"   className="block px-3 py-2 rounded hover:bg-gray-100">Tableau de bord</Link>
          <Link href="/invoices/new" className="block px-3 py-2 rounded hover:bg-gray-100">Nouvelle facture</Link>
          <Link href="/clients"     className="block px-3 py-2 rounded hover:bg-gray-100">Clients</Link>
          <Link href="/products"    className="block px-3 py-2 rounded hover:bg-gray-100">Produits</Link>
        </nav>
        <Link href="/settings" className="block px-3 py-2 rounded hover:bg-gray-100 text-sm text-gray-600">
          Paramètres
        </Link>
      </aside>
      <main className="flex-1 p-8 overflow-auto">{children}</main>
    </div>
  )
}
```

- [ ] **Step 7: Write dashboard stub page**

Create `src/app/(dashboard)/dashboard/page.tsx`:

```typescript
export default function DashboardPage() {
  return (
    <div>
      <h1 className="text-2xl font-semibold mb-2">Tableau de bord</h1>
      <p className="text-gray-500">Vos factures apparaîtront ici.</p>
    </div>
  )
}
```

- [ ] **Step 8: Verify build compiles**

```bash
npm run build
```

Expected: no TypeScript errors. Warnings about missing env vars are OK.

- [ ] **Step 9: Commit**

```bash
git add src/
git commit -m "feat: auth middleware, login/signup pages, dashboard shell"
```

---

## Task 5: VAT Calculation Utilities (TDD)

**Files:**
- Create: `src/lib/facturx/vat.ts`
- Create: `tests/facturx/vat.test.ts`

- [ ] **Step 1: Write failing tests**

Create `tests/facturx/vat.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { calculateLineItem, aggregateTotals } from '@/lib/facturx/vat'

describe('calculateLineItem', () => {
  it('calculates 20% TVA correctly', () => {
    const r = calculateLineItem(150, 8, 20)
    expect(r.totalHT).toBe(1200)
    expect(r.montantTva).toBe(240)
    expect(r.totalTTC).toBe(1440)
  })

  it('calculates 10% TVA correctly', () => {
    const r = calculateLineItem(100, 1, 10)
    expect(r.totalHT).toBe(100)
    expect(r.montantTva).toBe(10)
    expect(r.totalTTC).toBe(110)
  })

  it('calculates 5.5% TVA correctly', () => {
    const r = calculateLineItem(10, 3, 5.5)
    expect(r.totalHT).toBe(30)
    expect(r.montantTva).toBe(1.65)
    expect(r.totalTTC).toBe(31.65)
  })

  it('calculates 2.1% TVA correctly', () => {
    const r = calculateLineItem(100, 1, 2.1)
    expect(r.totalHT).toBe(100)
    expect(r.montantTva).toBe(2.10)
    expect(r.totalTTC).toBe(102.10)
  })

  it('calculates 0% TVA correctly', () => {
    const r = calculateLineItem(200, 2, 0)
    expect(r.totalHT).toBe(400)
    expect(r.montantTva).toBe(0)
    expect(r.totalTTC).toBe(400)
  })

  it('rounds to 2 decimal places', () => {
    const r = calculateLineItem(33.33, 3, 20)
    expect(r.totalHT).toBe(99.99)
    expect(r.montantTva).toBe(20)
    expect(r.totalTTC).toBe(119.99)
  })

  it('handles fractional quantities', () => {
    const r = calculateLineItem(100, 0.5, 20)
    expect(r.totalHT).toBe(50)
    expect(r.montantTva).toBe(10)
    expect(r.totalTTC).toBe(60)
  })
})

describe('aggregateTotals', () => {
  it('sums multiple lines correctly', () => {
    const lines = [
      { totalHT: 1200, montantTva: 240, totalTTC: 1440 },
      { totalHT: 500,  montantTva: 100, totalTTC: 600  },
    ]
    const t = aggregateTotals(lines)
    expect(t.totalHT).toBe(1700)
    expect(t.totalTva).toBe(340)
    expect(t.totalTTC).toBe(2040)
  })

  it('handles single line', () => {
    const lines = [{ totalHT: 100, montantTva: 20, totalTTC: 120 }]
    const t = aggregateTotals(lines)
    expect(t.totalHT).toBe(100)
    expect(t.totalTva).toBe(20)
    expect(t.totalTTC).toBe(120)
  })

  it('computes totalTTC as totalHT + totalTva (not sum of line TTC)', () => {
    // Ensures consistent rounding at the total level
    const lines = [
      { totalHT: 33.33, montantTva: 6.67, totalTTC: 40.00 },
      { totalHT: 33.33, montantTva: 6.67, totalTTC: 40.00 },
    ]
    const t = aggregateTotals(lines)
    expect(t.totalHT).toBe(66.66)
    expect(t.totalTva).toBe(13.34)
    expect(t.totalTTC).toBe(80)
  })
})
```

- [ ] **Step 2: Run — verify they fail**

```bash
npm test -- tests/facturx/vat.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/vat'`

- [ ] **Step 3: Implement `src/lib/facturx/vat.ts`**

```typescript
function round2(n: number): number {
  return Math.round(n * 100) / 100
}

export function calculateLineItem(
  prixUnitaireHT: number,
  quantite: number,
  tauxTva: number,
): { totalHT: number; montantTva: number; totalTTC: number } {
  const totalHT = round2(prixUnitaireHT * quantite)
  const montantTva = round2(totalHT * tauxTva / 100)
  const totalTTC = round2(totalHT + montantTva)
  return { totalHT, montantTva, totalTTC }
}

export function aggregateTotals(
  lines: Array<{ totalHT: number; montantTva: number; totalTTC: number }>,
): { totalHT: number; totalTva: number; totalTTC: number } {
  const totalHT = round2(lines.reduce((s, l) => s + l.totalHT, 0))
  const totalTva = round2(lines.reduce((s, l) => s + l.montantTva, 0))
  const totalTTC = round2(totalHT + totalTva)
  return { totalHT, totalTva, totalTTC }
}
```

- [ ] **Step 4: Run — verify they pass**

```bash
npm test -- tests/facturx/vat.test.ts
```

Expected: all 9 tests PASS.

- [ ] **Step 5: Commit**

```bash
git add src/lib/facturx/vat.ts tests/facturx/vat.test.ts
git commit -m "feat: VAT calculation helpers with full test coverage"
```

---

## Task 6: Factur-X Types (Zod Schemas, TDD)

**Files:**
- Create: `src/lib/facturx/types.ts`
- Create: `tests/facturx/fixtures/valid-invoice.json`
- Create: `tests/facturx/types.test.ts`

- [ ] **Step 1: Create the test fixture**

Create `tests/facturx/fixtures/valid-invoice.json`:

```json
{
  "id": "00000000-0000-0000-0000-000000000001",
  "numero": "FAC-2026-001",
  "dateEmission": "20260401",
  "dateEcheance": "20260501",
  "devise": "EUR",
  "seller": {
    "name": "Marie Dupont Design",
    "siret": "11000001100012",
    "tvaIntracom": "FR49110000011",
    "address": {
      "ligne1": "12 Rue de Rivoli",
      "codePostal": "75001",
      "ville": "Paris",
      "pays": "FR"
    },
    "iban": "FR7630004028379876543210943"
  },
  "buyer": {
    "name": "Acme SARL",
    "siret": "12345678900015",
    "address": {
      "ligne1": "50 Avenue des Champs",
      "codePostal": "75008",
      "ville": "Paris",
      "pays": "FR"
    }
  },
  "lineItems": [
    {
      "position": 1,
      "designation": "Prestation de conseil",
      "quantite": 8,
      "unite": "HEURE",
      "prixUnitaireHT": 150.00,
      "tauxTva": 20,
      "categorieTva": "S",
      "totalHT": 1200.00,
      "montantTva": 240.00,
      "totalTTC": 1440.00
    }
  ],
  "totalHT": 1200.00,
  "totalTva": 240.00,
  "totalTTC": 1440.00,
  "montantDu": 1440.00,
  "vatBreakdown": [
    {
      "categorieTva": "S",
      "tauxTva": 20,
      "baseHT": 1200.00,
      "montantTva": 240.00
    }
  ],
  "facturxProfile": "urn:factur-x.eu:1p0:en16931"
}
```

- [ ] **Step 2: Write failing tests**

Create `tests/facturx/types.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { CIIInvoiceSchema } from '@/lib/facturx/types'
import validInvoice from './fixtures/valid-invoice.json'

describe('CIIInvoiceSchema', () => {
  it('accepts a valid invoice', () => {
    expect(CIIInvoiceSchema.safeParse(validInvoice).success).toBe(true)
  })

  it('rejects missing numero', () => {
    const { numero, ...without } = validInvoice
    expect(CIIInvoiceSchema.safeParse(without).success).toBe(false)
  })

  it('rejects empty numero', () => {
    expect(CIIInvoiceSchema.safeParse({ ...validInvoice, numero: '' }).success).toBe(false)
  })

  it('rejects invalid dateEmission format (not YYYYMMDD)', () => {
    expect(CIIInvoiceSchema.safeParse({ ...validInvoice, dateEmission: '2026-04-01' }).success).toBe(false)
  })

  it('rejects empty lineItems array', () => {
    expect(CIIInvoiceSchema.safeParse({ ...validInvoice, lineItems: [] }).success).toBe(false)
  })

  it('rejects invalid seller SIRET (too short)', () => {
    const invalid = { ...validInvoice, seller: { ...validInvoice.seller, siret: '12345' } }
    expect(CIIInvoiceSchema.safeParse(invalid).success).toBe(false)
  })

  it('rejects invalid seller SIRET (non-digits)', () => {
    const invalid = { ...validInvoice, seller: { ...validInvoice.seller, siret: '1100000110001X' } }
    expect(CIIInvoiceSchema.safeParse(invalid).success).toBe(false)
  })

  it('rejects invalid TVA format', () => {
    const invalid = { ...validInvoice, seller: { ...validInvoice.seller, tvaIntracom: 'DE12345' } }
    expect(CIIInvoiceSchema.safeParse(invalid).success).toBe(false)
  })

  it('accepts invoice with no tvaIntracom (auto-entrepreneur)', () => {
    const { tvaIntracom, ...sellerWithout } = validInvoice.seller
    const invoice = { ...validInvoice, seller: sellerWithout }
    expect(CIIInvoiceSchema.safeParse(invoice).success).toBe(true)
  })

  it('rejects invalid VAT category code', () => {
    const badLine = { ...validInvoice.lineItems[0], categorieTva: 'X' }
    expect(CIIInvoiceSchema.safeParse({ ...validInvoice, lineItems: [badLine] }).success).toBe(false)
  })

  it('rejects invalid unit code', () => {
    const badLine = { ...validInvoice.lineItems[0], unite: 'INVALID' }
    expect(CIIInvoiceSchema.safeParse({ ...validInvoice, lineItems: [badLine] }).success).toBe(false)
  })
})
```

- [ ] **Step 3: Run — verify they fail**

```bash
npm test -- tests/facturx/types.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/types'`

- [ ] **Step 4: Implement `src/lib/facturx/types.ts`**

```typescript
import { z } from 'zod'

const VAT_CATEGORY_CODES = ['S', 'AA', 'AE', 'Z', 'E'] as const
const UNIT_CODES = ['UNITE', 'HEURE', 'JOUR', 'FORFAIT', 'M2', 'KG'] as const

const AddressSchema = z.object({
  ligne1: z.string().min(1),
  ligne2: z.string().optional(),
  codePostal: z.string().regex(/^\d{5}$/, 'Code postal invalide'),
  ville: z.string().min(1),
  pays: z.string().length(2).default('FR'),
})

const SellerSchema = z.object({
  name: z.string().min(1).max(200),
  siret: z.string().regex(/^\d{14}$/, 'SIRET doit être 14 chiffres'),
  tvaIntracom: z.string().regex(/^FR[0-9A-Z]{2}\d{9}$/, 'Format TVA invalide').optional(),
  address: AddressSchema,
  iban: z.string().optional(),
  bic: z.string().optional(),
})

const BuyerSchema = z.object({
  name: z.string().min(1).max(200),
  siret: z.string().regex(/^\d{14}$/).optional(),
  tvaIntracom: z.string().regex(/^[A-Z]{2}[0-9A-Z]{2,13}$/).optional(),
  address: AddressSchema,
})

const VatBreakdownSchema = z.object({
  categorieTva: z.enum(VAT_CATEGORY_CODES),
  tauxTva: z.number().min(0).max(100),
  baseHT: z.number(),
  montantTva: z.number(),
})

const LineItemSchema = z.object({
  position: z.number().int().positive(),
  designation: z.string().min(1).max(500),
  description: z.string().optional(),
  reference: z.string().optional(),
  quantite: z.number().positive(),
  unite: z.enum(UNIT_CODES),
  prixUnitaireHT: z.number(),
  tauxTva: z.number().min(0).max(100),
  categorieTva: z.enum(VAT_CATEGORY_CODES),
  totalHT: z.number(),
  montantTva: z.number(),
  totalTTC: z.number(),
})

export const CIIInvoiceSchema = z.object({
  id: z.string().uuid(),
  numero: z.string().min(1),
  dateEmission: z.string().regex(/^\d{8}$/, 'Format date invalide (AAAAMMJJ)'),
  dateEcheance: z.string().regex(/^\d{8}$/, 'Format date invalide (AAAAMMJJ)'),
  devise: z.string().length(3).default('EUR'),
  seller: SellerSchema,
  buyer: BuyerSchema,
  lineItems: z.array(LineItemSchema).min(1),
  totalHT: z.number(),
  totalTva: z.number(),
  totalTTC: z.number(),
  montantDu: z.number(),
  vatBreakdown: z.array(VatBreakdownSchema).min(1),
  notes: z.string().optional(),
  conditionsPaiement: z.string().optional(),
  modePaiement: z.enum(['VIREMENT', 'CHEQUE', 'CB', 'PRELEVEMENT']).default('VIREMENT'),
  facturxProfile: z.string().default('urn:factur-x.eu:1p0:en16931'),
})

export type CIIInvoice = z.infer<typeof CIIInvoiceSchema>
export type CIILineItem = z.infer<typeof LineItemSchema>
export type CIISeller = z.infer<typeof SellerSchema>
export type CIIBuyer = z.infer<typeof BuyerSchema>
export type VatBreakdown = z.infer<typeof VatBreakdownSchema>
```

- [ ] **Step 5: Run — verify they pass**

```bash
npm test -- tests/facturx/types.test.ts
```

Expected: all 11 tests PASS.

- [ ] **Step 6: Commit**

```bash
git add src/lib/facturx/types.ts tests/facturx/
git commit -m "feat: Zod CII invoice schema with full validation tests"
```

---

## Task 7: Constants

**Files:**
- Create: `src/lib/facturx/constants/vat-rates.ts`
- Create: `src/lib/facturx/constants/unit-codes.ts`
- Create: `src/lib/facturx/constants/namespaces.ts`

- [ ] **Step 1: Write `vat-rates.ts`**

```typescript
export const VAT_RATES = [20, 10, 5.5, 2.1, 0] as const
export type VatRate = (typeof VAT_RATES)[number]

export function vatCategoryForRate(rate: number): string {
  if (rate === 20 || rate === 10) return 'S'
  if (rate === 5.5) return 'AA'
  if (rate === 2.1) return 'AE'
  if (rate === 0) return 'Z'
  throw new Error(`Taux TVA inconnu : ${rate}`)
}

export const VAT_RATE_LABELS: Record<number, string> = {
  20: '20% — Taux normal',
  10: '10% — Taux intermédiaire',
  5.5: '5,5% — Taux réduit',
  2.1: '2,1% — Taux super-réduit',
  0: '0% — Exonéré / Intracommunautaire',
}
```

- [ ] **Step 2: Write `unit-codes.ts`**

```typescript
export const UNIT_CODE_MAP: Record<string, string> = {
  UNITE:   'C62',
  HEURE:   'HUR',
  JOUR:    'DAY',
  FORFAIT: 'LS',
  M2:      'MTK',
  KG:      'KGM',
}

export const UNIT_LABELS: Record<string, string> = {
  UNITE:   'Unité',
  HEURE:   'Heure',
  JOUR:    'Jour',
  FORFAIT: 'Forfait',
  M2:      'm²',
  KG:      'kg',
}
```

- [ ] **Step 3: Write `namespaces.ts`**

```typescript
export const NS = {
  rsm: 'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100',
  ram: 'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100',
  udt: 'urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100',
} as const

export const FACTURX_EN16931_URN = 'urn:factur-x.eu:1p0:en16931'
```

- [ ] **Step 4: Commit**

```bash
git add src/lib/facturx/constants/
git commit -m "feat: facturx constants — VAT rates, unit codes, XML namespaces"
```

---

## Task 8: Business Rules Engine (TDD)

**Files:**
- Create: `src/lib/facturx/validation/errors.ts`
- Create: `src/lib/facturx/rules/br-rules.ts`
- Create: `src/lib/facturx/rules/fr-rules.ts`
- Create: `src/lib/facturx/rules/index.ts`
- Create: `tests/facturx/rules.test.ts`

- [ ] **Step 1: Write `errors.ts` first (rules depend on it)**

Create `src/lib/facturx/validation/errors.ts`:

```typescript
const FR_ERRORS: Record<string, string> = {
  'BR-01':    'Le montant total de la facture doit être supérieur à 0.',
  'BR-CO-15': 'Le total TTC ne correspond pas à la somme des lignes. Rechargez la page.',
  'BR-CO-16': 'Le total TTC ne correspond pas au HT + TVA.',
  'BR-S-08':  'Votre numéro de TVA est requis pour les prestations soumises à TVA.',
  'BR-Z-10':  'Le numéro de TVA du client est requis pour les opérations intracommunautaires.',
  'BR-E-01':  "Le motif d'exonération de TVA est requis.",
  'BR-FR-01': 'Votre numéro SIRET est manquant ou invalide. Vérifiez vos paramètres.',
  'BR-FR-02': 'Le format de votre numéro TVA est incorrect (attendu : FR + 2 caractères + 9 chiffres).',
  'BR-FR-03': 'Le numéro de facture est invalide.',
  'BR-FR-04': "La date d'échéance ne peut pas être antérieure à la date d'émission.",
  'ZOD_INVALID': 'Certains champs obligatoires sont manquants ou invalides.',
}

export function toUserError(code: string): string {
  return FR_ERRORS[code] ?? `Erreur de validation inconnue (${code}).`
}
```

- [ ] **Step 2: Write failing tests**

Create `tests/facturx/rules.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { runBusinessRules } from '@/lib/facturx/rules'
import type { CIIInvoice } from '@/lib/facturx/types'
import base from './fixtures/valid-invoice.json'

const valid = base as unknown as CIIInvoice

function codes(invoice: unknown) {
  return runBusinessRules(invoice as CIIInvoice).map(e => e.code)
}

describe('BR-01: invoice total > 0', () => {
  it('fails when totalHT is 0', () => {
    expect(codes({ ...valid, totalHT: 0 })).toContain('BR-01')
  })
  it('passes for valid invoice', () => {
    expect(codes(valid)).not.toContain('BR-01')
  })
})

describe('BR-CO-15: totalTTC matches sum of line TTCs', () => {
  it('fails when totalTTC does not match line sum', () => {
    expect(codes({ ...valid, totalTTC: 9999 })).toContain('BR-CO-15')
  })
  it('passes for valid invoice', () => {
    expect(codes(valid)).not.toContain('BR-CO-15')
  })
  it('allows 0.01 tolerance', () => {
    expect(codes({ ...valid, totalTTC: 1440.01 })).not.toContain('BR-CO-15')
  })
})

describe('BR-CO-16: totalTTC = totalHT + totalTva', () => {
  it('fails when totalTTC != totalHT + totalTva', () => {
    expect(codes({ ...valid, totalTTC: 9999, montantDu: 9999 })).toContain('BR-CO-16')
  })
  it('passes for valid invoice', () => {
    expect(codes(valid)).not.toContain('BR-CO-16')
  })
})

describe('BR-S-08: seller TVA required when charging VAT', () => {
  it('fails when seller has no TVA and line uses S category', () => {
    const sellerNoTva = { ...valid.seller, tvaIntracom: undefined }
    expect(codes({ ...valid, seller: sellerNoTva })).toContain('BR-S-08')
  })
  it('passes when seller has TVA', () => {
    expect(codes(valid)).not.toContain('BR-S-08')
  })
  it('passes when lines use E category (exempt)', () => {
    const exemptLine = { ...valid.lineItems[0], categorieTva: 'E' as const, tauxTva: 0 }
    const sellerNoTva = { ...valid.seller, tvaIntracom: undefined }
    const invoice = { ...valid, seller: sellerNoTva, lineItems: [exemptLine] }
    expect(codes(invoice)).not.toContain('BR-S-08')
  })
})

describe('BR-Z-10: buyer TVA required for zero-rated', () => {
  it('fails when buyer has no TVA and line is Z category', () => {
    const zeroLine = { ...valid.lineItems[0], categorieTva: 'Z' as const, tauxTva: 0, montantTva: 0, totalTTC: valid.lineItems[0].totalHT }
    expect(codes({ ...valid, lineItems: [zeroLine] })).toContain('BR-Z-10')
  })
  it('passes when buyer has TVA for Z category', () => {
    const zeroLine = { ...valid.lineItems[0], categorieTva: 'Z' as const, tauxTva: 0, montantTva: 0, totalTTC: valid.lineItems[0].totalHT }
    const buyerWithTva = { ...valid.buyer, tvaIntracom: 'FR49123456789' }
    expect(codes({ ...valid, buyer: buyerWithTva, lineItems: [zeroLine] })).not.toContain('BR-Z-10')
  })
})

describe('BR-FR-01: seller SIRET required and Luhn-valid', () => {
  it('fails when SIRET is missing', () => {
    const sellerNoSiret = { ...valid.seller, siret: '' }
    expect(codes({ ...valid, seller: sellerNoSiret })).toContain('BR-FR-01')
  })
  it('fails when SIRET fails Luhn check', () => {
    const sellerBadSiret = { ...valid.seller, siret: '11000001100099' }
    expect(codes({ ...valid, seller: sellerBadSiret })).toContain('BR-FR-01')
  })
  it('passes for Luhn-valid SIRET', () => {
    expect(codes(valid)).not.toContain('BR-FR-01')
  })
})

describe('BR-FR-02: seller TVA format', () => {
  it('fails for wrong TVA format', () => {
    const sellerBadTva = { ...valid.seller, tvaIntracom: 'DE123456789' }
    expect(codes({ ...valid, seller: sellerBadTva })).toContain('BR-FR-02')
  })
  it('passes when tvaIntracom is absent (auto-entrepreneur)', () => {
    const { tvaIntracom, ...sellerNoTva } = valid.seller
    // But BR-S-08 will fire — so add E category line to avoid it
    const exemptLine = { ...valid.lineItems[0], categorieTva: 'E' as const, tauxTva: 0 }
    expect(codes({ ...valid, seller: sellerNoTva, lineItems: [exemptLine] })).not.toContain('BR-FR-02')
  })
  it('passes for valid FR TVA', () => {
    expect(codes(valid)).not.toContain('BR-FR-02')
  })
})

describe('BR-FR-03: invoice number valid', () => {
  it('fails when numero is empty', () => {
    expect(codes({ ...valid, numero: '' })).toContain('BR-FR-03')
  })
  it('fails when numero contains XML-unsafe chars', () => {
    expect(codes({ ...valid, numero: 'FAC<2026>001' })).toContain('BR-FR-03')
  })
  it('passes for normal invoice number', () => {
    expect(codes(valid)).not.toContain('BR-FR-03')
  })
})

describe('BR-FR-04: due date >= issue date', () => {
  it('fails when echeance is before emission', () => {
    expect(codes({ ...valid, dateEcheance: '20260301' })).toContain('BR-FR-04')
  })
  it('passes when echeance equals emission', () => {
    expect(codes({ ...valid, dateEcheance: '20260401' })).not.toContain('BR-FR-04')
  })
  it('passes for valid invoice', () => {
    expect(codes(valid)).not.toContain('BR-FR-04')
  })
})

describe('runBusinessRules collects all errors', () => {
  it('returns multiple errors when multiple rules fail', () => {
    const broken = {
      ...valid,
      totalHT: 0,
      totalTTC: 9999,
      numero: '',
    }
    const result = codes(broken)
    expect(result.length).toBeGreaterThan(1)
    expect(result).toContain('BR-01')
    expect(result).toContain('BR-FR-03')
  })
})
```

- [ ] **Step 3: Run — verify they fail**

```bash
npm test -- tests/facturx/rules.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/rules'`

- [ ] **Step 4: Implement `br-rules.ts`**

Create `src/lib/facturx/rules/br-rules.ts`:

```typescript
import type { CIIInvoice } from '../types'

const round2 = (n: number) => Math.round(n * 100) / 100

function br01(invoice: CIIInvoice): string | null {
  return invoice.totalHT > 0 ? null : 'BR-01'
}

function brCo15(invoice: CIIInvoice): string | null {
  const lineSum = round2(invoice.lineItems.reduce((s, l) => s + l.totalTTC, 0))
  return Math.abs(lineSum - invoice.totalTTC) <= 0.01 ? null : 'BR-CO-15'
}

function brCo16(invoice: CIIInvoice): string | null {
  const expected = round2(invoice.totalHT + invoice.totalTva)
  return Math.abs(expected - invoice.totalTTC) <= 0.01 ? null : 'BR-CO-16'
}

function brS08(invoice: CIIInvoice): string | null {
  const hasVatS = invoice.lineItems.some(l => l.categorieTva === 'S')
  if (hasVatS && !invoice.seller.tvaIntracom) return 'BR-S-08'
  return null
}

function brZ10(invoice: CIIInvoice): string | null {
  const hasVatZ = invoice.lineItems.some(l => l.categorieTva === 'Z')
  if (hasVatZ && !invoice.buyer.tvaIntracom) return 'BR-Z-10'
  return null
}

export const BR_RULES: Array<(i: CIIInvoice) => string | null> = [
  br01, brCo15, brCo16, brS08, brZ10,
]
```

- [ ] **Step 5: Implement `fr-rules.ts`**

Create `src/lib/facturx/rules/fr-rules.ts`:

```typescript
import type { CIIInvoice } from '../types'

function luhnValid(siret: string): boolean {
  if (!/^\d{14}$/.test(siret)) return false
  let sum = 0
  for (let i = 0; i < 14; i++) {
    let n = parseInt(siret[i], 10)
    if (i % 2 === 0) {
      n *= 2
      if (n > 9) n -= 9
    }
    sum += n
  }
  return sum % 10 === 0
}

function brFr01(invoice: CIIInvoice): string | null {
  return luhnValid(invoice.seller.siret) ? null : 'BR-FR-01'
}

function brFr02(invoice: CIIInvoice): string | null {
  if (!invoice.seller.tvaIntracom) return null
  return /^FR[0-9A-Z]{2}\d{9}$/.test(invoice.seller.tvaIntracom) ? null : 'BR-FR-02'
}

function brFr03(invoice: CIIInvoice): string | null {
  if (!invoice.numero) return 'BR-FR-03'
  return /[<>&"']/.test(invoice.numero) ? 'BR-FR-03' : null
}

function brFr04(invoice: CIIInvoice): string | null {
  return invoice.dateEcheance >= invoice.dateEmission ? null : 'BR-FR-04'
}

export const FR_RULES: Array<(i: CIIInvoice) => string | null> = [
  brFr01, brFr02, brFr03, brFr04,
]
```

- [ ] **Step 6: Implement `rules/index.ts`**

Create `src/lib/facturx/rules/index.ts`:

```typescript
import type { CIIInvoice } from '../types'
import { BR_RULES } from './br-rules'
import { FR_RULES } from './fr-rules'
import { toUserError } from '../validation/errors'

export interface BusinessRuleError {
  code: string
  message: string
}

export function runBusinessRules(invoice: CIIInvoice): BusinessRuleError[] {
  const errors: BusinessRuleError[] = []
  for (const rule of [...BR_RULES, ...FR_RULES]) {
    const code = rule(invoice)
    if (code) errors.push({ code, message: toUserError(code) })
  }
  return errors
}
```

- [ ] **Step 7: Run — verify they pass**

```bash
npm test -- tests/facturx/rules.test.ts
```

Expected: all tests PASS.

- [ ] **Step 8: Commit**

```bash
git add src/lib/facturx/rules/ src/lib/facturx/validation/errors.ts tests/facturx/rules.test.ts
git commit -m "feat: EN 16931 + FNFE-MPE business rule engine with full test coverage"
```

---

## Task 9: CII XML Builder (TDD)

**Files:**
- Create: `src/lib/facturx/builder/xml.builder.ts`
- Create: `tests/facturx/xml.builder.test.ts`

- [ ] **Step 1: Write failing tests**

Create `tests/facturx/xml.builder.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { buildCIIXml } from '@/lib/facturx/builder/xml.builder'
import type { CIIInvoice } from '@/lib/facturx/types'
import base from './fixtures/valid-invoice.json'

const invoice = base as unknown as CIIInvoice

describe('buildCIIXml', () => {
  it('returns a string', () => {
    expect(typeof buildCIIXml(invoice)).toBe('string')
  })

  it('starts with XML declaration', () => {
    const xml = buildCIIXml(invoice)
    expect(xml.startsWith('<?xml')).toBe(true)
  })

  it('contains Factur-X EN16931 profile URN (BT-24)', () => {
    expect(buildCIIXml(invoice)).toContain('urn:factur-x.eu:1p0:en16931')
  })

  it('contains TypeCode 380 (commercial invoice)', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:TypeCode>380</ram:TypeCode>')
  })

  it('contains invoice number BT-1', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:ID>FAC-2026-001</ram:ID>')
  })

  it('contains issue date BT-2 in YYYYMMDD format', () => {
    expect(buildCIIXml(invoice)).toContain('>20260401<')
  })

  it('contains seller name BT-27', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:Name>Marie Dupont Design</ram:Name>')
  })

  it('contains seller SIRET BT-30 with schemeID 0002', () => {
    const xml = buildCIIXml(invoice)
    expect(xml).toContain('11000001100012')
    expect(xml).toContain('schemeID="0002"')
  })

  it('contains seller TVA BT-31', () => {
    expect(buildCIIXml(invoice)).toContain('FR49110000011')
  })

  it('contains seller IBAN BT-84', () => {
    expect(buildCIIXml(invoice)).toContain('FR7630004028379876543210943')
  })

  it('contains buyer name BT-44', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:Name>Acme SARL</ram:Name>')
  })

  it('contains buyer SIRET BT-47', () => {
    expect(buildCIIXml(invoice)).toContain('12345678900015')
  })

  it('contains line designation BT-153', () => {
    expect(buildCIIXml(invoice)).toContain('Prestation de conseil')
  })

  it('contains line quantity with unit code BT-129/130', () => {
    const xml = buildCIIXml(invoice)
    expect(xml).toContain('unitCode="HUR"')
    expect(xml).toContain('>8<')
  })

  it('contains line unit price BT-146', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:ChargeAmount>150.0000</ram:ChargeAmount>')
  })

  it('contains line total HT BT-131', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:LineTotalAmount>1200.00</ram:LineTotalAmount>')
  })

  it('contains VAT category S and rate 20 (BT-151/152)', () => {
    const xml = buildCIIXml(invoice)
    expect(xml).toContain('<ram:CategoryCode>S</ram:CategoryCode>')
    expect(xml).toContain('<ram:RateApplicablePercent>20</ram:RateApplicablePercent>')
  })

  it('contains currency EUR BT-5', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>')
  })

  it('contains total HT BT-106', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:LineTotalAmount>1200.00</ram:LineTotalAmount>')
  })

  it('contains TVA total BT-110', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:TaxTotalAmount')
    expect(buildCIIXml(invoice)).toContain('>240.00<')
  })

  it('contains grand total TTC BT-112', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:GrandTotalAmount>1440.00</ram:GrandTotalAmount>')
  })

  it('contains due payable amount BT-115', () => {
    expect(buildCIIXml(invoice)).toContain('<ram:DuePayableAmount>1440.00</ram:DuePayableAmount>')
  })

  it('contains due date BT-9', () => {
    expect(buildCIIXml(invoice)).toContain('>20260501<')
  })

  it('contains all required CII namespaces', () => {
    const xml = buildCIIXml(invoice)
    expect(xml).toContain('urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100')
    expect(xml).toContain('urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100')
    expect(xml).toContain('urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100')
  })

  it('omits SEPA TypeCode block when no IBAN provided', () => {
    const noIban = { ...invoice, seller: { ...invoice.seller, iban: undefined } }
    expect(buildCIIXml(noIban)).not.toContain('TypeCode>58<')
  })
})
```

- [ ] **Step 2: Run — verify they fail**

```bash
npm test -- tests/facturx/xml.builder.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/builder/xml.builder'`

- [ ] **Step 3: Implement `xml.builder.ts`**

Create `src/lib/facturx/builder/xml.builder.ts`:

```typescript
import { create } from 'xmlbuilder2'
import type { CIIInvoice } from '../types'
import { NS } from '../constants/namespaces'
import { UNIT_CODE_MAP } from '../constants/unit-codes'

export function buildCIIXml(invoice: CIIInvoice): string {
  const root = create({ version: '1.0', encoding: 'UTF-8' })
    .ele('rsm:CrossIndustryInvoice', {
      'xmlns:rsm': NS.rsm,
      'xmlns:ram': NS.ram,
      'xmlns:udt': NS.udt,
    })

  // Block 1: Exchange context
  root
    .ele('rsm:ExchangedDocumentContext')
    .ele('ram:GuidelineSpecifiedDocumentContextParameter')
    .ele('ram:ID').txt(invoice.facturxProfile)
    .up().up().up()

  // Block 2: Document header
  root
    .ele('rsm:ExchangedDocument')
    .ele('ram:ID').txt(invoice.numero).up()
    .ele('ram:TypeCode').txt('380').up()
    .ele('ram:IssueDateTime')
    .ele('udt:DateTimeString', { format: '102' }).txt(invoice.dateEmission)
    .up().up().up()

  // Block 3: Supply chain trade transaction
  const txn = root.ele('rsm:SupplyChainTradeTransaction')

  // Line items
  for (const line of invoice.lineItems) {
    txn
      .ele('ram:IncludedSupplyChainTradeLineItem')
      .ele('ram:AssociatedDocumentLineDocument')
      .ele('ram:LineID').txt(String(line.position)).up()
      .up()
      .ele('ram:SpecifiedTradeProduct')
      .ele('ram:Name').txt(line.designation).up()
      .up()
      .ele('ram:SpecifiedLineTradeAgreement')
      .ele('ram:NetPriceProductTradePrice')
      .ele('ram:ChargeAmount').txt(line.prixUnitaireHT.toFixed(4))
      .up().up().up()
      .ele('ram:SpecifiedLineTradeDelivery')
      .ele('ram:BilledQuantity', { unitCode: UNIT_CODE_MAP[line.unite] ?? 'C62' })
      .txt(String(line.quantite))
      .up().up()
      .ele('ram:SpecifiedLineTradeSettlement')
      .ele('ram:ApplicableTradeTax')
      .ele('ram:TypeCode').txt('VAT').up()
      .ele('ram:CategoryCode').txt(line.categorieTva).up()
      .ele('ram:RateApplicablePercent').txt(String(line.tauxTva))
      .up().up()
      .ele('ram:SpecifiedTradeSettlementLineMonetarySummation')
      .ele('ram:LineTotalAmount').txt(line.totalHT.toFixed(2))
      .up().up().up().up()
  }

  // Header trade agreement
  const agreement = txn.ele('ram:ApplicableHeaderTradeAgreement')

  // Seller
  const seller = agreement.ele('ram:SellerTradeParty')
  seller.ele('ram:Name').txt(invoice.seller.name).up()
  seller
    .ele('ram:SpecifiedLegalOrganization')
    .ele('ram:ID', { schemeID: '0002' }).txt(invoice.seller.siret)
    .up().up()
  if (invoice.seller.tvaIntracom) {
    seller
      .ele('ram:SpecifiedTaxRegistration')
      .ele('ram:ID', { schemeID: 'VA' }).txt(invoice.seller.tvaIntracom)
      .up().up()
  }
  seller
    .ele('ram:PostalTradeAddress')
    .ele('ram:LineOne').txt(invoice.seller.address.ligne1).up()
    .ele('ram:PostcodeCode').txt(invoice.seller.address.codePostal).up()
    .ele('ram:CityName').txt(invoice.seller.address.ville).up()
    .ele('ram:CountryID').txt(invoice.seller.address.pays)
    .up().up()
  seller.up()

  // Buyer
  const buyer = agreement.ele('ram:BuyerTradeParty')
  buyer.ele('ram:Name').txt(invoice.buyer.name).up()
  if (invoice.buyer.siret) {
    buyer
      .ele('ram:SpecifiedLegalOrganization')
      .ele('ram:ID', { schemeID: '0002' }).txt(invoice.buyer.siret)
      .up().up()
  }
  if (invoice.buyer.tvaIntracom) {
    buyer
      .ele('ram:SpecifiedTaxRegistration')
      .ele('ram:ID', { schemeID: 'VA' }).txt(invoice.buyer.tvaIntracom)
      .up().up()
  }
  buyer
    .ele('ram:PostalTradeAddress')
    .ele('ram:LineOne').txt(invoice.buyer.address.ligne1).up()
    .ele('ram:PostcodeCode').txt(invoice.buyer.address.codePostal).up()
    .ele('ram:CityName').txt(invoice.buyer.address.ville).up()
    .ele('ram:CountryID').txt(invoice.buyer.address.pays)
    .up().up()
  buyer.up()
  agreement.up()

  // Header trade delivery (minimal)
  txn.ele('ram:ApplicableHeaderTradeDelivery').up()

  // Header trade settlement
  const settlement = txn.ele('ram:ApplicableHeaderTradeSettlement')

  if (invoice.seller.iban) {
    settlement
      .ele('ram:SpecifiedTradeSettlementPaymentMeans')
      .ele('ram:TypeCode').txt('58').up()
      .ele('ram:PayeePartyCreditorFinancialAccount')
      .ele('ram:IBANID').txt(invoice.seller.iban)
      .up().up().up()
  }

  settlement.ele('ram:InvoiceCurrencyCode').txt(invoice.devise).up()

  // VAT breakdown
  for (const vat of invoice.vatBreakdown) {
    settlement
      .ele('ram:ApplicableTradeTax')
      .ele('ram:CalculatedAmount').txt(vat.montantTva.toFixed(2)).up()
      .ele('ram:TypeCode').txt('VAT').up()
      .ele('ram:BasisAmount').txt(vat.baseHT.toFixed(2)).up()
      .ele('ram:CategoryCode').txt(vat.categorieTva).up()
      .ele('ram:RateApplicablePercent').txt(String(vat.tauxTva))
      .up().up()
  }

  // Payment terms with due date
  settlement
    .ele('ram:SpecifiedTradePaymentTerms')
    .ele('ram:DueDateDateTime')
    .ele('udt:DateTimeString', { format: '102' }).txt(invoice.dateEcheance)
    .up().up().up()

  // Monetary summary
  settlement
    .ele('ram:SpecifiedTradeSettlementHeaderMonetarySummation')
    .ele('ram:LineTotalAmount').txt(invoice.totalHT.toFixed(2)).up()
    .ele('ram:TaxBasisTotalAmount').txt(invoice.totalHT.toFixed(2)).up()
    .ele('ram:TaxTotalAmount', { currencyID: invoice.devise }).txt(invoice.totalTva.toFixed(2)).up()
    .ele('ram:GrandTotalAmount').txt(invoice.totalTTC.toFixed(2)).up()
    .ele('ram:DuePayableAmount').txt(invoice.montantDu.toFixed(2))
    .up().up()

  settlement.up()
  txn.up()

  return root.end({ prettyPrint: true })
}
```

- [ ] **Step 4: Run — verify they pass**

```bash
npm test -- tests/facturx/xml.builder.test.ts
```

Expected: all 26 tests PASS.

- [ ] **Step 5: Commit**

```bash
git add src/lib/facturx/builder/xml.builder.ts tests/facturx/xml.builder.test.ts
git commit -m "feat: CII XML builder — full EN 16931 COMFORT structure with 26 tests"
```

---

## Task 10: PDF/A-3b Builder (TDD)

**Files:**
- Create: `src/lib/facturx/builder/pdf.builder.ts`
- Create: `tests/facturx/pdf.builder.test.ts`

- [ ] **Step 1: Write failing tests**

Create `tests/facturx/pdf.builder.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { buildPdfA3 } from '@/lib/facturx/builder/pdf.builder'
import type { CIIInvoice } from '@/lib/facturx/types'
import base from './fixtures/valid-invoice.json'

const invoice = base as unknown as CIIInvoice

describe('buildPdfA3', () => {
  it('returns a Uint8Array', async () => {
    const result = await buildPdfA3(invoice)
    expect(result).toBeInstanceOf(Uint8Array)
  })

  it('output is non-empty (> 10KB)', async () => {
    const result = await buildPdfA3(invoice)
    expect(result.length).toBeGreaterThan(10_000)
  })

  it('output starts with %PDF', async () => {
    const result = await buildPdfA3(invoice)
    const header = new TextDecoder().decode(result.slice(0, 4))
    expect(header).toBe('%PDF')
  })

  it('output contains PDF/A-3b XMP declaration', async () => {
    const result = await buildPdfA3(invoice)
    const text = new TextDecoder().decode(result)
    expect(text).toContain('pdfaid:part')
    expect(text).toContain('pdfaid:conformance')
  })

  it('output declares part=3 and conformance=B', async () => {
    const result = await buildPdfA3(invoice)
    const text = new TextDecoder().decode(result)
    expect(text).toContain('>3<')
    expect(text).toContain('>B<')
  })

  it('output contains seller name', async () => {
    const result = await buildPdfA3(invoice)
    const text = new TextDecoder().decode(result)
    expect(text).toContain('Marie Dupont Design')
  })

  it('output contains invoice number', async () => {
    const result = await buildPdfA3(invoice)
    const text = new TextDecoder().decode(result)
    expect(text).toContain('FAC-2026-001')
  })
})
```

- [ ] **Step 2: Run — verify they fail**

```bash
npm test -- tests/facturx/pdf.builder.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/builder/pdf.builder'`

- [ ] **Step 3: Implement `pdf.builder.ts`**

Create `src/lib/facturx/builder/pdf.builder.ts`:

```typescript
import { PDFDocument, StandardFonts, PDFName, rgb, type RGB } from 'pdf-lib'
import type { CIIInvoice } from '../types'

const A4 = { width: 595.28, height: 841.89 }
const BLUE: RGB = rgb(0.18, 0.38, 0.78)
const GRAY: RGB = rgb(0.5, 0.5, 0.5)
const BLACK: RGB = rgb(0.1, 0.1, 0.1)

export async function buildPdfA3(invoice: CIIInvoice): Promise<Uint8Array> {
  const pdfDoc = await PDFDocument.create()

  pdfDoc.setTitle(`Facture ${invoice.numero}`)
  pdfDoc.setAuthor(invoice.seller.name)
  pdfDoc.setProducer('Factur-Simple v1.0')
  pdfDoc.setCreator('Factur-Simple v1.0')
  pdfDoc.setCreationDate(new Date())
  pdfDoc.setModificationDate(new Date())

  injectXmpMetadata(pdfDoc, invoice)

  const page = pdfDoc.addPage([A4.width, A4.height])
  const hv = await pdfDoc.embedFont(StandardFonts.Helvetica)
  const hvb = await pdfDoc.embedFont(StandardFonts.HelveticaBold)

  let y = A4.height - 60

  // ── Seller block (top-left) ──────────────────────────────────
  page.drawText(invoice.seller.name, { x: 50, y, size: 16, font: hvb, color: BLACK })
  y -= 18
  page.drawText(invoice.seller.address.ligne1, { x: 50, y, size: 9, font: hv, color: GRAY })
  y -= 13
  page.drawText(`${invoice.seller.address.codePostal} ${invoice.seller.address.ville}`, { x: 50, y, size: 9, font: hv, color: GRAY })
  y -= 13
  page.drawText(`SIRET : ${invoice.seller.siret}`, { x: 50, y, size: 9, font: hv, color: GRAY })
  if (invoice.seller.tvaIntracom) {
    y -= 13
    page.drawText(`N° TVA : ${invoice.seller.tvaIntracom}`, { x: 50, y, size: 9, font: hv, color: GRAY })
  }

  // ── Invoice label (top-right) ────────────────────────────────
  page.drawText('FACTURE', { x: A4.width - 210, y: A4.height - 60, size: 24, font: hvb, color: BLUE })
  page.drawText(`N° ${invoice.numero}`, { x: A4.width - 210, y: A4.height - 88, size: 10, font: hv })
  page.drawText(`Date : ${fmt(invoice.dateEmission)}`, { x: A4.width - 210, y: A4.height - 103, size: 9, font: hv, color: GRAY })
  page.drawText(`Échéance : ${fmt(invoice.dateEcheance)}`, { x: A4.width - 210, y: A4.height - 117, size: 9, font: hv, color: GRAY })

  y -= 30
  page.drawLine({ start: { x: 50, y }, end: { x: A4.width - 50, y }, thickness: 0.5, color: rgb(0.85, 0.85, 0.85) })
  y -= 22

  // ── Buyer block ──────────────────────────────────────────────
  page.drawText('Facturer à :', { x: 50, y, size: 8, font: hvb, color: GRAY })
  y -= 14
  page.drawText(invoice.buyer.name, { x: 50, y, size: 11, font: hvb })
  y -= 14
  page.drawText(invoice.buyer.address.ligne1, { x: 50, y, size: 9, font: hv, color: GRAY })
  y -= 13
  page.drawText(`${invoice.buyer.address.codePostal} ${invoice.buyer.address.ville}`, { x: 50, y, size: 9, font: hv, color: GRAY })
  if (invoice.buyer.siret) {
    y -= 13
    page.drawText(`SIRET : ${invoice.buyer.siret}`, { x: 50, y, size: 9, font: hv, color: GRAY })
  }

  y -= 30

  // ── Line items table ─────────────────────────────────────────
  const cols = { desc: 55, qty: 310, unit: 355, pu: 400, tva: 455, total: 505 }

  page.drawRectangle({ x: 50, y: y - 4, width: A4.width - 100, height: 18, color: BLUE })
  const wh = rgb(1, 1, 1)
  page.drawText('Désignation',  { x: cols.desc,  y, size: 8, font: hvb, color: wh })
  page.drawText('Qté',          { x: cols.qty,   y, size: 8, font: hvb, color: wh })
  page.drawText('Unité',        { x: cols.unit,  y, size: 8, font: hvb, color: wh })
  page.drawText('P.U. HT',      { x: cols.pu,    y, size: 8, font: hvb, color: wh })
  page.drawText('TVA',          { x: cols.tva,   y, size: 8, font: hvb, color: wh })
  page.drawText('Total HT',     { x: cols.total, y, size: 8, font: hvb, color: wh })
  y -= 20

  for (const line of invoice.lineItems) {
    page.drawText(line.designation.slice(0, 48), { x: cols.desc, y, size: 8, font: hv })
    page.drawText(String(line.quantite),           { x: cols.qty,   y, size: 8, font: hv })
    page.drawText(line.unite,                       { x: cols.unit,  y, size: 8, font: hv })
    page.drawText(fmtAmt(line.prixUnitaireHT),     { x: cols.pu,    y, size: 8, font: hv })
    page.drawText(`${line.tauxTva}%`,              { x: cols.tva,   y, size: 8, font: hv })
    page.drawText(fmtAmt(line.totalHT),            { x: cols.total, y, size: 8, font: hv })
    y -= 15
    if (line.description) {
      page.drawText(line.description.slice(0, 70), { x: cols.desc + 5, y, size: 7, font: hv, color: GRAY })
      y -= 12
    }
  }

  y -= 8
  page.drawLine({ start: { x: 50, y }, end: { x: A4.width - 50, y }, thickness: 0.5, color: rgb(0.85, 0.85, 0.85) })
  y -= 18

  // ── Totals ───────────────────────────────────────────────────
  const tx = A4.width - 220
  page.drawText('Total HT :', { x: tx, y, size: 9, font: hv })
  page.drawText(fmtAmt(invoice.totalHT), { x: tx + 110, y, size: 9, font: hv })
  y -= 14

  for (const vat of invoice.vatBreakdown) {
    page.drawText(`TVA ${vat.tauxTva}% :`, { x: tx, y, size: 9, font: hv })
    page.drawText(fmtAmt(vat.montantTva), { x: tx + 110, y, size: 9, font: hv })
    y -= 14
  }

  page.drawLine({ start: { x: tx, y: y + 4 }, end: { x: A4.width - 50, y: y + 4 }, thickness: 0.5, color: GRAY })
  y -= 4

  page.drawText('Total TTC :', { x: tx, y, size: 11, font: hvb })
  page.drawText(fmtAmt(invoice.totalTTC), { x: tx + 110, y, size: 11, font: hvb, color: BLUE })
  y -= 30

  // ── Payment ──────────────────────────────────────────────────
  if (invoice.seller.iban) {
    page.drawText('Règlement par virement :', { x: 50, y, size: 8, font: hvb })
    y -= 13
    page.drawText(`IBAN : ${invoice.seller.iban}`, { x: 50, y, size: 8, font: hv, color: GRAY })
  }

  // ── Footer ───────────────────────────────────────────────────
  page.drawText(
    'Document conforme Factur-X EN 16931 — généré par Factur-Simple',
    { x: 50, y: 28, size: 7, font: hv, color: rgb(0.65, 0.65, 0.65) },
  )

  return pdfDoc.save()
}

function injectXmpMetadata(pdfDoc: PDFDocument, invoice: CIIInvoice): void {
  const now = new Date().toISOString()
  const xmp = `<?xpacket begin="\uFEFF" id="W5M0MpCehiHzreSzNTczkc9d"?>
<x:xmpmeta xmlns:x="adobe:ns:meta/">
  <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
    <rdf:Description rdf:about=""
        xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/"
        xmlns:dc="http://purl.org/dc/elements/1.1/"
        xmlns:xmp="http://ns.adobe.com/xap/1.0/"
        xmlns:pdf="http://ns.adobe.com/pdf/1.3/">
      <pdfaid:part>3</pdfaid:part>
      <pdfaid:conformance>B</pdfaid:conformance>
      <dc:title><rdf:Alt><rdf:li xml:lang="x-default">Facture ${invoice.numero}</rdf:li></rdf:Alt></dc:title>
      <dc:creator><rdf:Seq><rdf:li>${escXml(invoice.seller.name)}</rdf:li></rdf:Seq></dc:creator>
      <xmp:CreateDate>${now}</xmp:CreateDate>
      <xmp:ModifyDate>${now}</xmp:ModifyDate>
      <xmp:CreatorTool>Factur-Simple v1.0</xmp:CreatorTool>
      <pdf:Producer>Factur-Simple v1.0</pdf:Producer>
    </rdf:Description>
  </rdf:RDF>
</x:xmpmeta>
<?xpacket end="w"?>`

  const xmpBytes = Buffer.from(xmp, 'utf8')
  const stream = pdfDoc.context.stream(xmpBytes, {
    Type: 'Metadata',
    Subtype: 'XML',
    Length: xmpBytes.length,
  })
  pdfDoc.catalog.set(PDFName.of('Metadata'), pdfDoc.context.register(stream))
}

function fmt(yyyymmdd: string): string {
  return `${yyyymmdd.slice(6, 8)}/${yyyymmdd.slice(4, 6)}/${yyyymmdd.slice(0, 4)}`
}

function fmtAmt(n: number): string {
  return n.toLocaleString('fr-FR', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' €'
}

function escXml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
}
```

- [ ] **Step 4: Run — verify they pass**

```bash
npm test -- tests/facturx/pdf.builder.test.ts
```

Expected: all 7 tests PASS.

- [ ] **Step 5: Commit**

```bash
git add src/lib/facturx/builder/pdf.builder.ts tests/facturx/pdf.builder.test.ts
git commit -m "feat: PDF/A-3b invoice builder with XMP metadata and layout"
```

---

## Task 11: XML Embedding into PDF (TDD)

**Files:**
- Create: `src/lib/facturx/builder/embed.ts`
- Create: `tests/facturx/embed.test.ts`

- [ ] **Step 1: Write failing tests**

Create `tests/facturx/embed.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { embedXmlInPdf } from '@/lib/facturx/builder/embed'
import { PDFDocument } from 'pdf-lib'

async function minimalPdf(): Promise<Uint8Array> {
  const doc = await PDFDocument.create()
  doc.addPage()
  return doc.save()
}

describe('embedXmlInPdf', () => {
  it('returns a Uint8Array', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<Invoice/>')
    expect(result).toBeInstanceOf(Uint8Array)
  })

  it('result is larger than the original PDF', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<Invoice>some content</Invoice>')
    expect(result.length).toBeGreaterThan(pdf.length)
  })

  it('result starts with %PDF', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<Invoice/>')
    expect(new TextDecoder().decode(result.slice(0, 4))).toBe('%PDF')
  })

  it('result contains filename factur-x.xml', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<Invoice/>')
    expect(new TextDecoder().decode(result)).toContain('factur-x.xml')
  })

  it('result contains the embedded XML content', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<CrossIndustryInvoice>test-marker</CrossIndustryInvoice>')
    expect(new TextDecoder().decode(result)).toContain('test-marker')
  })

  it('result contains AFRelationship', async () => {
    const pdf = await minimalPdf()
    const result = await embedXmlInPdf(pdf, '<Invoice/>')
    expect(new TextDecoder().decode(result)).toContain('AFRelationship')
  })
})
```

- [ ] **Step 2: Run — verify they fail**

```bash
npm test -- tests/facturx/embed.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx/builder/embed'`

- [ ] **Step 3: Implement `embed.ts`**

Create `src/lib/facturx/builder/embed.ts`:

```typescript
import { PDFDocument, AFRelationship } from 'pdf-lib'

export async function embedXmlInPdf(
  pdfBytes: Uint8Array,
  xmlString: string,
): Promise<Uint8Array> {
  const pdfDoc = await PDFDocument.load(pdfBytes)
  const xmlBytes = new TextEncoder().encode(xmlString)

  await pdfDoc.attach(xmlBytes, 'factur-x.xml', {
    mimeType: 'text/xml',
    description: 'Factur-X EN 16931 Invoice',
    creationDate: new Date(),
    modificationDate: new Date(),
    afRelationship: AFRelationship.Alternative,
  })

  return pdfDoc.save()
}
```

- [ ] **Step 4: Run — verify they pass**

```bash
npm test -- tests/facturx/embed.test.ts
```

Expected: all 6 tests PASS.

- [ ] **Step 5: Commit**

```bash
git add src/lib/facturx/builder/embed.ts tests/facturx/embed.test.ts
git commit -m "feat: XML embedding into PDF with AFRelationship=Alternative"
```

---

## Task 12: Public API + End-to-End Test

**Files:**
- Create: `src/lib/facturx/index.ts`
- Create: `tests/facturx/index.test.ts`

- [ ] **Step 1: Write failing tests**

Create `tests/facturx/index.test.ts`:

```typescript
import { describe, it, expect } from 'vitest'
import { generateFacturX, FacturXValidationError } from '@/lib/facturx'
import base from './fixtures/valid-invoice.json'

const valid = base

describe('generateFacturX — happy path', () => {
  it('returns a Uint8Array', async () => {
    const result = await generateFacturX(valid)
    expect(result).toBeInstanceOf(Uint8Array)
  })

  it('output is larger than 10KB', async () => {
    const result = await generateFacturX(valid)
    expect(result.length).toBeGreaterThan(10_000)
  })

  it('output starts with %PDF', async () => {
    const result = await generateFacturX(valid)
    expect(new TextDecoder().decode(result.slice(0, 4))).toBe('%PDF')
  })

  it('output contains embedded factur-x.xml', async () => {
    const result = await generateFacturX(valid)
    expect(new TextDecoder().decode(result)).toContain('factur-x.xml')
  })

  it('output contains Factur-X profile URN', async () => {
    const result = await generateFacturX(valid)
    expect(new TextDecoder().decode(result)).toContain('urn:factur-x.eu:1p0:en16931')
  })

  it('output contains seller name from invoice', async () => {
    const result = await generateFacturX(valid)
    expect(new TextDecoder().decode(result)).toContain('Marie Dupont Design')
  })
})

describe('generateFacturX — validation errors', () => {
  it('throws FacturXValidationError for Zod-invalid input', async () => {
    await expect(generateFacturX({ numero: '' })).rejects.toBeInstanceOf(FacturXValidationError)
  })

  it('throws FacturXValidationError when BR-01 fails (zero total)', async () => {
    const broken = { ...valid, totalHT: 0, totalTTC: 0, montantDu: 0 }
    await expect(generateFacturX(broken)).rejects.toBeInstanceOf(FacturXValidationError)
  })

  it('error contains French message for BR-01', async () => {
    const broken = { ...valid, totalHT: 0, totalTTC: 0, montantDu: 0 }
    try {
      await generateFacturX(broken)
    } catch (e) {
      expect(e).toBeInstanceOf(FacturXValidationError)
      const err = e as FacturXValidationError
      expect(err.errors.some(x => x.code === 'BR-01')).toBe(true)
      expect(err.errors[0].message).toContain('supérieur à 0')
    }
  })

  it('throws for invalid SIRET failing Luhn', async () => {
    const broken = { ...valid, seller: { ...valid.seller, siret: '11000001100099' } }
    await expect(generateFacturX(broken)).rejects.toBeInstanceOf(FacturXValidationError)
  })
})
```

- [ ] **Step 2: Run — verify they fail**

```bash
npm test -- tests/facturx/index.test.ts
```

Expected: FAIL — `Cannot find module '@/lib/facturx'`

- [ ] **Step 3: Implement `index.ts`**

Create `src/lib/facturx/index.ts`:

```typescript
import { CIIInvoiceSchema, type CIIInvoice } from './types'
import { runBusinessRules, type BusinessRuleError } from './rules'
import { buildCIIXml } from './builder/xml.builder'
import { buildPdfA3 } from './builder/pdf.builder'
import { embedXmlInPdf } from './builder/embed'
import { toUserError } from './validation/errors'

export class FacturXValidationError extends Error {
  constructor(public readonly errors: BusinessRuleError[]) {
    super(`Factur-X validation failed: ${errors.map(e => e.code).join(', ')}`)
    this.name = 'FacturXValidationError'
  }
}

export async function generateFacturX(invoiceData: unknown): Promise<Uint8Array> {
  const parsed = CIIInvoiceSchema.safeParse(invoiceData)
  if (!parsed.success) {
    throw new FacturXValidationError([{
      code: 'ZOD_INVALID',
      message: toUserError('ZOD_INVALID'),
    }])
  }

  const invoice: CIIInvoice = parsed.data

  const ruleErrors = runBusinessRules(invoice)
  if (ruleErrors.length > 0) throw new FacturXValidationError(ruleErrors)

  const xmlString = buildCIIXml(invoice)
  const pdfBytes = await buildPdfA3(invoice)
  return embedXmlInPdf(pdfBytes, xmlString)
}

export { CIIInvoiceSchema, type CIIInvoice } from './types'
export { runBusinessRules, type BusinessRuleError } from './rules'
export { buildCIIXml } from './builder/xml.builder'
export { toUserError } from './validation/errors'
```

- [ ] **Step 4: Run — verify they pass**

```bash
npm test -- tests/facturx/index.test.ts
```

Expected: all 10 tests PASS.

- [ ] **Step 5: Run the full test suite**

```bash
npm test
```

Expected: all tests in `tests/facturx/` PASS. Total should be 70+ tests across 7 files with 0 failures.

- [ ] **Step 6: Run coverage**

```bash
npm run test:coverage
```

Expected: `src/lib/facturx/` coverage near 100% (statements, branches, functions).

- [ ] **Step 7: Final commit**

```bash
git add src/lib/facturx/index.ts tests/facturx/index.test.ts
git commit -m "feat: generateFacturX public API — end-to-end compliance engine complete"
```

---

## Phase 1 Complete ✓

At this point:
- Next.js 14 app scaffolded and building cleanly
- Supabase schema applied with all RLS policies
- Auth middleware, login, signup, and dashboard shell working
- `src/lib/facturx/` compliance engine fully built and tested:
  - Zod schemas validate all EN 16931 fields
  - All BR- and BR-FR- business rules implemented and tested
  - CII XML builder generates correct Factur-X EN 16931 COMFORT XML
  - PDF/A-3b builder with XMP metadata
  - XML embedded into PDF with `AFRelationship=Alternative`
  - Single `generateFacturX()` entry point tested end-to-end

**Next:** See `docs/superpowers/plans/phase2.md` for the UI + API implementation plan.
