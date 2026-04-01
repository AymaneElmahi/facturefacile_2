# Factur-Simple — Full Product Design

**Date:** 2026-04-02  
**Status:** Approved  
**Approach:** B — Foundation + Compliance Engine first, then UI + API  

---

## Scope (MVP)

- French B2B Factur-X invoicing SaaS
- No billing/Stripe (all features open to authenticated users)
- No INSEE/SIRENE API (manual SIRET entry with Luhn checksum validation)
- No live browser preview (generate + download only)
- No multi-currency (EUR only)
- Email sending via Brevo included

---

## Phase 1 — Foundation + Compliance Engine

### 1.1 Project Scaffold

```
npx create-next-app@latest factur-simple --typescript --tailwind --app
npx shadcn@latest init
npm install @supabase/supabase-js @supabase/ssr pdf-lib xmlbuilder2 zod
npm install -D supabase vitest @vitest/coverage-v8
```

- TypeScript strict mode enforced (`tsconfig.json`)
- Path aliases: `@/*` → `./src/*`
- `.env.local`: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `BREVO_API_KEY`

### 1.2 Database (Supabase PostgreSQL)

Full schema as defined in `docs/TECHNICAL_BLUEPRINT.md §2`. Five tables:

| Table | Purpose |
|---|---|
| `profiles` | One per user — legal identity, address, invoice settings |
| `clients` | Buyer records (EN 16931 BG-8) |
| `products` | Reusable catalogue items |
| `invoices` | Invoice headers with denormalized totals |
| `line_items` | Per-invoice line items with stored calculations |
| `audit_log` | Append-only immutable log |

All tables: RLS enabled, `owner_id = auth.uid()` policy. `audit_log` insert restricted to service role only.

Migration file: `supabase/migrations/001_initial_schema.sql`

### 1.3 Auth

- Supabase Auth (email + password, EU region)
- Middleware: all `/dashboard/*` routes require authenticated session
- Post-login redirect: if `profiles` row doesn't exist → `/dashboard/settings` (onboarding)
- Once profile exists → `/dashboard`

### 1.4 Supabase Clients

- `src/lib/supabase/client.ts` — browser client (`createBrowserClient`)
- `src/lib/supabase/server.ts` — server client (`createServerClient` with cookie handling for RSC + API routes)

---

### 1.5 Compliance Engine — `src/lib/facturx/`

The entire engine is pure TypeScript, framework-agnostic, fully unit-tested. It has one public entry point.

#### Public API

```typescript
// src/lib/facturx/index.ts
export async function generateFacturX(invoice: CIIInvoice): Promise<Uint8Array>
```

Takes a validated `CIIInvoice` object, returns a PDF/A-3b `Uint8Array` with `factur-x.xml` embedded.

#### `types.ts` — Zod schemas

Zod schemas model every mandatory EN 16931 COMFORT field. Key types:

```typescript
CIIInvoice          // full invoice (seller + buyer + lines + totals)
CIILineItem         // per-line data
CIISeller           // BG-4: seller identity + address
CIIBuyer            // BG-7: buyer identity + address
CIITotals           // BT-106/110/112/115
CIIVatBreakdown     // one entry per VAT rate (S/AA/AE/Z/E)
```

Zod validates all fields before any generation begins. Invalid input throws `ZodError` — never reaches XML builder.

#### `constants/`

- `vat-rates.ts` — rate→category mapping: `20%→S`, `10%→S`, `5.5%→AA`, `2.1%→AE`, `0%→Z`, `exempt→E`. Category `S` covers both 20% and 10% (rate stored separately on line item). Allowed rates: `[20, 10, 5.5, 2.1, 0]`.
- `unit-codes.ts` — UN/ECE Rec 20 codes: `UNITE→C62`, `HEURE→HUR`, `JOUR→DAY`, `FORFAIT→LS`, `M2→MTK`, `KG→KGM`
- `namespaces.ts` — CII XML namespace URIs + Factur-X EN16931 profile URN

#### `rules/` — Business Rule Engine

Each rule is a pure function `(invoice: CIIInvoice) => string | null` (returns error code or null if passes).

**EN 16931 BR- rules implemented:**
- `BR-01`: Invoice total HT > 0
- `BR-CO-15`: `total_ttc === sum(line_item.total_ttc)` (±0.01 tolerance)
- `BR-CO-16`: `total_ttc === total_ht + total_tva` (±0.01 tolerance)
- `BR-S-08`: If any line has VAT category S, seller VAT number required
- `BR-Z-10`: If VAT category Z, buyer VAT number required (EU B2B)
- `BR-E-01`: If VAT category E (exempt), reason text required

**FNFE-MPE FR- rules implemented:**
- `BR-FR-01`: Seller SIRET required (14 digits, Luhn valid)
- `BR-FR-02`: Seller TVA format: `FR` + 2-char key + 9-digit SIREN (regex)
- `BR-FR-03`: Invoice number format non-empty, no special chars
- `BR-FR-04`: Due date must be >= issue date

Rule runner: `runBusinessRules(invoice): BusinessRuleError[]` — runs all rules, collects all errors (not fail-fast).

#### `builder/xml.builder.ts` — CII XML Generator

Uses `xmlbuilder2` to construct the full CII tree:

1. `ExchangedDocumentContext` — profile declaration (`urn:factur-x.eu:1p0:en16931`)
2. `ExchangedDocument` — BT-1 (ID), BT-3 (TypeCode=380), BT-2 (IssueDateTime)
3. `SupplyChainTradeTransaction`:
   - One `IncludedSupplyChainTradeLineItem` per line
   - `ApplicableHeaderTradeAgreement` — seller + buyer trade parties
   - `ApplicableHeaderTradeDelivery` — delivery (minimal for COMFORT)
   - `ApplicableHeaderTradeSettlement` — VAT breakdown + monetary summary + payment terms + IBAN

Output: UTF-8 XML string, BOM included.

#### `builder/pdf.builder.ts` — PDF/A-3b Visual Layout

Uses `pdf-lib`:
- A4 page (595 × 842 pts)
- Embedded Helvetica (subset) — no external font references
- XMP metadata block declares `pdfaid:part=3`, `pdfaid:conformance=B`
- sRGB output intent (PDF/A color requirement)
- Layout: header (seller info + logo placeholder), buyer block, line items table, VAT summary footer, payment info
- All monetary values formatted as French locale (`1 234,56 €`)

#### `builder/embed.ts` — XML → PDF/A-3b Attachment

```typescript
await pdfDoc.attach(xmlBytes, 'factur-x.xml', {
  mimeType: 'text/xml',
  description: 'Factur-X EN 16931 Invoice',
  afRelationship: AFRelationship.Alternative,
})
```

Registers the attachment in the PDF's EmbeddedFiles name tree per PDF/A-3 spec.

#### `validation/errors.ts` — French Error Mapping

Maps every rule code to a plain-language French message. Raw XML errors/Zod paths never reach the user.

```typescript
const FR_ERRORS: Record<string, string> = {
  'BR-01': 'Le montant total de la facture doit être supérieur à 0.',
  'BR-CO-15': 'Le total TTC ne correspond pas à la somme des lignes. Rechargez la page.',
  'BR-CO-16': 'Le total TTC ne correspond pas au HT + TVA.',
  'BR-FR-01': 'Votre numéro SIRET est manquant ou invalide. Vérifiez vos paramètres.',
  'BR-FR-02': 'Le format de votre numéro TVA est incorrect (attendu : FR + 2 chiffres + SIREN).',
  'BR-FR-03': 'Le numéro de facture est invalide.',
  'BR-FR-04': 'La date d\'échéance ne peut pas être antérieure à la date d\'émission.',
  'BR-S-08': 'Votre numéro de TVA est requis pour les prestations soumises à TVA.',
  'BR-Z-10': 'Le numéro de TVA du client est requis pour les opérations intracommunautaires.',
  'BR-E-01': 'Le motif d\'exonération de TVA est requis.',
  'ZOD_INVALID': 'Certains champs obligatoires sont manquants ou invalides.',
}
```

---

### 1.6 Unit Tests (`tests/facturx/`)

Tests run with Vitest. Coverage target: 100% of compliance engine.

| Test file | What it covers |
|---|---|
| `types.test.ts` | Zod schema accepts valid input, rejects invalid |
| `vat.test.ts` | HT→TVA→TTC calculation helpers, all 5 rates |
| `rules.test.ts` | Each BR- and BR-FR- rule passes/fails correctly |
| `xml.builder.test.ts` | XML output matches golden fixture (`fixtures/expected-output.xml`) |
| `embed.test.ts` | Output PDF contains embedded file named `factur-x.xml` |
| `index.test.ts` | End-to-end: valid invoice in → PDF/A-3b Uint8Array out |

Golden fixture: `tests/facturx/fixtures/valid-invoice.json` + `expected-output.xml`

---

## Phase 2 — UI + API

### 2.1 App Router Structure

```
src/app/
├── layout.tsx                    # Root layout, Supabase provider
├── page.tsx                      # Redirect: auth? → /dashboard : → /login
├── (auth)/
│   ├── login/page.tsx
│   └── signup/page.tsx
└── (dashboard)/
    ├── layout.tsx                # Sidebar + top nav shell
    ├── dashboard/page.tsx        # Invoice list
    ├── invoices/
    │   ├── new/page.tsx          # Invoice editor
    │   └── [id]/page.tsx         # Invoice detail + download
    ├── clients/
    │   ├── page.tsx
    │   └── [id]/page.tsx
    ├── products/page.tsx
    └── settings/page.tsx         # Business profile (onboarding)
```

### 2.2 API Routes

```
src/app/api/
├── invoices/
│   ├── route.ts                  # POST: create DRAFT invoice
│   └── [id]/
│       ├── route.ts              # GET, PATCH, DELETE
│       └── generate/route.ts    # POST: Factur-X generation pipeline ⭐
├── clients/route.ts              # GET list, POST create
├── clients/[id]/route.ts        # GET, PATCH, DELETE
├── products/route.ts
└── products/[id]/route.ts
```

### 2.3 Generate Route — Orchestration

`POST /api/invoices/[id]/generate`:

1. Auth check (Supabase JWT)
2. Fetch invoice + line_items + profile + client (must be DRAFT)
3. Map DB rows → `CIIInvoice` (typed)
4. `validateInvoiceInput(ciiInvoice)` via Zod — throws on invalid
5. `runBusinessRules(ciiInvoice)` — collects all rule errors
6. If errors → return 422 with mapped French messages (never raw XML)
7. `generateFacturX(ciiInvoice)` → `Uint8Array`
8. Upload to Supabase Storage: `invoices/{owner_id}/{invoice_id}.pdf`
9. Update invoice: `status=GENERATED`, `pdf_storage_path`, `pdf_generated_at`
10. Insert `audit_log` entry via service role
11. Return `{ success: true, downloadUrl: signedUrl }` (1h signed URL)

### 2.4 Invoice Editor

- Form state managed with React `useState` + `useReducer` for line items
- `useVatCalculation` hook: `(lines) => { totalHT, totalTVA, totalTTC, vatBreakdown }` — pure calculation, runs on every line change
- Line items: add/remove/reorder, search/select from products catalogue
- Client selector: search from saved clients or enter new inline
- Sequential invoice numbering: `{prefix}-{year}-{padded_number}` auto-generated on form init, shown read-only
- On "Générer": POST to generate route → progress state → success (download link) or error (French message)

### 2.5 Business Profile (Onboarding)

- SIRET: 14-digit, Luhn checksum validated client-side
- TVA: regex `FR[0-9A-Z]{2}[0-9]{9}` (auto-entrepreneurs can leave blank — franchise en base)
- NAF/APE: 4 digits + 1 letter, validated against list in `constants/naf-codes.ts`
- Form saves to `profiles` table on submit

### 2.6 Email (Brevo)

`src/lib/email/brevo.ts` — calls Brevo transactional email API:
- Attaches the generated PDF from Supabase Storage
- French default template (sender name, subject, body)
- On success: update invoice `status=SENT`, insert audit log

### 2.7 Audit Log

Server-side only. Inserted via Supabase service role client (bypasses RLS). Events:
`INVOICE_CREATED`, `INVOICE_GENERATED`, `INVOICE_SENT`, `INVOICE_DOWNLOADED`, `INVOICE_CANCELLED`

---

## Testing Strategy

- **Unit tests** (Vitest): all of `src/lib/facturx/` — 100% coverage target
- **Integration tests**: generate route with a real Supabase test project or local `supabase start`
- **Manual verification**: open generated PDF in Adobe Acrobat / PDF/A validator, inspect embedded XML
- **Golden file diffing**: XML output compared byte-for-byte against `expected-output.xml` fixture

Zero tolerance: any failing test blocks the phase from being marked complete.

---

## Key Constraints (non-negotiable)

- PDF output: PDF/A-3b with `factur-x.xml` embedded, `AFRelationship=Alternative`
- Use `pdf-lib` for generation — never `react-pdf` for final output
- Fiscal logic stays in `src/lib/facturx/` — never scattered elsewhere
- Never expose raw XML errors or Zod paths to the user
- All EU data — Supabase EU region
- TypeScript strict throughout
