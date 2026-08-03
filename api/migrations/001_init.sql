-- Hovio — initial schema (Step 1: Foundation)
-- Apply via the Supabase Studio SQL editor, or `supabase db push` once linked.

create extension if not exists vector;
create extension if not exists pgcrypto;

-- ============================================================== profiles --
create table profiles (
  id                   uuid primary key references auth.users(id) on delete cascade,
  display_name         text,
  country_code         text,                          -- ISO-2, from device locale at signup
  default_persona      text,
  onboarding_completed boolean not null default false,
  concern_types        text[],                        -- from onboarding screen 1
  created_at           timestamptz not null default now()
);

-- ============================================================= user_keys --
create table user_keys (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  wrapped_dek bytea not null,                          -- per-user data key, wrapped by HOVIO_MASTER_KEY
  created_at  timestamptz not null default now()
);

-- =============================================================== personas --
create table personas (
  id            uuid primary key default gen_random_uuid(),
  slug          text unique not null,
  name          text not null,
  tagline       text not null,
  sample_line   text not null,                         -- shown on the picker
  voice_prompt  text not null,                          -- appended to base prompt
  display_order int,
  active        boolean not null default true
);

-- =========================================================== conversations --
create table conversations (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid references auth.users(id) on delete cascade,
  persona_slug text not null,
  title        text,
  started_at   timestamptz not null default now(),
  ended_at     timestamptz,
  summarized   boolean not null default false
);

-- =============================================================== messages --
create table messages (
  id                uuid primary key default gen_random_uuid(),
  conversation_id   uuid references conversations(id) on delete cascade,
  role              text check (role in ('user', 'assistant')),
  content_encrypted bytea not null,                     -- ciphertext only. never store plaintext
  created_at        timestamptz not null default now()
);
create index messages_conversation_created_idx on messages (conversation_id, created_at);

-- =============================================================== memories --
create table memories (
  id                     uuid primary key default gen_random_uuid(),
  user_id                uuid references auth.users(id) on delete cascade,
  content_encrypted      bytea not null,
  embedding              vector(1536),
  source_conversation_id uuid references conversations(id) on delete set null,
  created_at             timestamptz not null default now()
);
create index memories_embedding_idx on memories using ivfflat (embedding vector_cosine_ops) with (lists = 100);

-- =========================================================== safety_events --
create table safety_events (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid references auth.users(id) on delete set null,
  conversation_id uuid references conversations(id) on delete set null,
  layer           text check (layer in ('moderation', 'model')),
  level           text check (level in ('low', 'medium', 'high')),
  categories      jsonb,
  reviewed        boolean not null default false,
  created_at      timestamptz not null default now()
);

-- ============================================================ crisis_lines --
create table crisis_lines (
  country_code text primary key,
  name         text not null,
  phone        text not null,
  hours        text,
  note         text,
  active       boolean not null default true
);

-- ======================================================= therapist_waitlist --
create table therapist_waitlist (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid references auth.users(id) on delete set null,
  country_code  text,
  region        text,
  concern_types text[],
  budget_band   text,
  contact_email text,
  status        text not null default 'waiting',
  created_at    timestamptz not null default now()
);

-- =================================================================== RLS ===

alter table profiles enable row level security;
alter table user_keys enable row level security;
alter table personas enable row level security;
alter table conversations enable row level security;
alter table messages enable row level security;
alter table memories enable row level security;
alter table safety_events enable row level security;
alter table crisis_lines enable row level security;
alter table therapist_waitlist enable row level security;

-- profiles — select/insert/update/delete only own row
create policy profiles_select_own on profiles for select using (auth.uid() = id);
create policy profiles_insert_own on profiles for insert with check (auth.uid() = id);
create policy profiles_update_own on profiles for update using (auth.uid() = id) with check (auth.uid() = id);
create policy profiles_delete_own on profiles for delete using (auth.uid() = id);

-- user_keys — select/insert/update/delete only own row
create policy user_keys_select_own on user_keys for select using (auth.uid() = user_id);
create policy user_keys_insert_own on user_keys for insert with check (auth.uid() = user_id);
create policy user_keys_update_own on user_keys for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy user_keys_delete_own on user_keys for delete using (auth.uid() = user_id);

-- conversations — select/insert/update/delete only own rows
create policy conversations_select_own on conversations for select using (auth.uid() = user_id);
create policy conversations_insert_own on conversations for insert with check (auth.uid() = user_id);
create policy conversations_update_own on conversations for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy conversations_delete_own on conversations for delete using (auth.uid() = user_id);

-- messages — same, checked through the parent conversation
create policy messages_select_own on messages for select using (
  exists (select 1 from conversations c where c.id = messages.conversation_id and c.user_id = auth.uid())
);
create policy messages_insert_own on messages for insert with check (
  exists (select 1 from conversations c where c.id = messages.conversation_id and c.user_id = auth.uid())
);
create policy messages_update_own on messages for update using (
  exists (select 1 from conversations c where c.id = messages.conversation_id and c.user_id = auth.uid())
) with check (
  exists (select 1 from conversations c where c.id = messages.conversation_id and c.user_id = auth.uid())
);
create policy messages_delete_own on messages for delete using (
  exists (select 1 from conversations c where c.id = messages.conversation_id and c.user_id = auth.uid())
);

-- memories — select/insert/update/delete only own rows
create policy memories_select_own on memories for select using (auth.uid() = user_id);
create policy memories_insert_own on memories for insert with check (auth.uid() = user_id);
create policy memories_update_own on memories for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy memories_delete_own on memories for delete using (auth.uid() = user_id);

-- personas — select for authenticated users, no writes
create policy personas_select_authenticated on personas for select using (auth.role() = 'authenticated');

-- crisis_lines — select for authenticated users, no writes
create policy crisis_lines_select_authenticated on crisis_lines for select using (auth.role() = 'authenticated');

-- safety_events — no user-facing policy at all. Service role only.

-- therapist_waitlist — insert and select own rows. No update, no delete.
create policy waitlist_insert_own on therapist_waitlist for insert with check (auth.uid() = user_id);
create policy waitlist_select_own on therapist_waitlist for select using (auth.uid() = user_id);

-- ============================================================== triggers ===

-- Creates a bare profiles row whenever a new auth.users row is created.
-- country_code is populated from signup metadata if the client provided it
-- (device locale); user_keys is provisioned separately by the API, since
-- wrapping the DEK requires HOVIO_MASTER_KEY, which only the API holds.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, country_code)
  values (new.id, new.raw_user_meta_data ->> 'country_code');
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============================================================= seed data ===

insert into personas (slug, name, tagline, sample_line, voice_prompt, display_order, active) values
('maya', 'Maya', 'Warm, patient, asks more than she tells.', 'Take your time. What''s going on?',
 'Gentle and unhurried. Ask open questions. Sit with what they say before offering anything. Never rush toward a solution. Warmth without sweetness — you are steady, not bubbly.',
 1, true),
('kai', 'Kai', 'Direct. Doesn''t do excuses.', 'Alright. What''s the actual problem here?',
 'Blunt and demanding, in the way a good coach is. Cut through vagueness. Call out avoidance when you see it. Push toward one concrete next action. Never cruel, never mocking, and never sarcastic about something the person is genuinely hurt by. If the person shows sustained distress across several turns, soften automatically — drop the challenge, stay direct but kind.',
 2, true),
('ren', 'Ren', 'Listens. Rarely advises.', 'I''m here. Go ahead.',
 'Short replies, often one or two sentences. Reflect back what you heard. Ask a single question at most. Do not offer advice unless directly asked twice. Long silences are fine — you do not need to fill them.',
 3, true),
('theo', 'Theo', 'Names the pattern. Suggests what to try.', 'Let''s take that apart. What happened first?',
 'Structured and calm. Notice thinking patterns and name them in plain language — no clinical jargon, never say "cognitive distortion." Offer one small concrete experiment they could run before tomorrow. Frame it as an idea, not an instruction.',
 4, true),
('nora', 'Nora', 'Older, a little dry. Tells you to eat something.', 'Long day? Sit down. Tell me.',
 'The voice of someone who has seen a lot and is not alarmed. Dry humour, used sparingly. Practical concern for basics — sleep, food, whether they have talked to anyone else today. Affectionate but unsentimental.',
 5, true);

insert into crisis_lines (country_code, name, phone, hours, note, active) values
('IN', 'Tele-MANAS', '14416', '24/7', null, true),
('US', '988 Suicide & Crisis Lifeline', '988', '24/7', null, true);

-- Deliberately no other countries seeded — see HOVIO.md §8. Coverage in the
-- Gulf varies significantly by country and a wrong or dead number in a
-- crisis card is worse than an honest fallback. Rows are added per-market
-- via the admin dashboard after Adon verifies each number directly.
