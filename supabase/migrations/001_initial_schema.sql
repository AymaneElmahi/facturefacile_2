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
