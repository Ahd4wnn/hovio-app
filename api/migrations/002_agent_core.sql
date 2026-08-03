-- Hovio — agent core, memory, and hardening support (Steps 2, 3, 6, 9)
-- Apply via the Supabase Studio SQL editor after 001_init.sql.

-- ============================================================ token_usage --
-- Per-request token logging: cost tracking + daily cap enforcement (§12).
create table token_usage (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid references auth.users(id) on delete cascade,
  conversation_id  uuid references conversations(id) on delete set null,
  prompt_tokens    int not null default 0,
  completion_tokens int not null default 0,
  total_tokens     int not null default 0,
  created_at       timestamptz not null default now()
);
create index token_usage_user_created_idx on token_usage (user_id, created_at);

alter table token_usage enable row level security;
-- Service role only — same posture as safety_events. Users never read cost/usage rows directly.

-- ======================================================== persona_switches --
-- "Log every switch — the pattern tells us which companions work." (§6)
create table persona_switches (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid references auth.users(id) on delete cascade,
  conversation_id uuid references conversations(id) on delete cascade,
  from_persona    text,
  to_persona      text not null,
  created_at      timestamptz not null default now()
);
create index persona_switches_created_idx on persona_switches (created_at);

alter table persona_switches enable row level security;
-- Service role only. This is an internal analytics log, not user-facing data.

-- ============================================================== match_memories --
-- Cosine-similarity search used by both recall_memory (threshold 0.75, top 5)
-- and the save_memory dedup check (threshold 0.95, top 1). Service-role calls
-- only, so we filter by p_user_id explicitly rather than relying on RLS.
create or replace function match_memories(
  p_user_id uuid,
  p_query_embedding vector(1536),
  p_match_threshold float,
  p_match_count int
)
returns table (
  id uuid,
  content_encrypted bytea,
  similarity float
)
language sql stable
as $$
  select
    memories.id,
    memories.content_encrypted,
    1 - (memories.embedding <=> p_query_embedding) as similarity
  from memories
  where memories.user_id = p_user_id
    and 1 - (memories.embedding <=> p_query_embedding) > p_match_threshold
  order by memories.embedding <=> p_query_embedding
  limit p_match_count;
$$;
