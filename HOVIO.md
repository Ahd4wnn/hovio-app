# HOVIO — Build Specification

You are building **Hovio**, an iOS app. This document is the complete brief. Read it fully before writing code. Build in the order given in **Build Order** at the end. Stop at each checkpoint and report.

---

## 1. What this is

An AI companion app. A person opens it, picks one of five companions, and talks. The companion remembers them across sessions. It is free.

It is **not** therapy. It never claims to be. A therapist marketplace is planned but is not in this build — this build collects a waitlist for it.

**Audience:** India, US, Middle East. English only. No regional language support.

**The two things that make it worth using instead of ChatGPT:**
1. Five distinct companions with genuinely different voices.
2. Persistent memory — it remembers what you told it last week.

Both are core. Neither is optional polish.

---

## 2. Stack

| Layer | Choice |
|---|---|
| App | **Native Swift — SwiftUI, iOS 17+** |
| Backend | FastAPI, Python 3.11 |
| DB / Auth | Supabase (Postgres + pgvector + Auth) |
| LLM | OpenAI `gpt-4.1-nano-2025-04-14` |
| Embeddings | OpenAI `text-embedding-3-small` (1536 dim) |
| Moderation | OpenAI `omni-moderation-latest` |

**Repo:** `/Hovio` (Xcode project), `/api` (FastAPI), `/api/migrations` (SQL).

### iOS app conventions

- **SwiftUI** throughout. UIKit only where SwiftUI genuinely can't do it.
- **Swift Concurrency** — `async`/`await` and `AsyncSequence`. No completion handlers, no Combine.
- **Observation** — `@Observable` macro for view models, not `ObservableObject`.
- **Swift Package Manager** for dependencies. Only two: `supabase-swift` and `swift-collections` if needed. Nothing else without asking.
- **No third-party networking library.** `URLSession` is sufficient, including for SSE.
- Target iOS 17.0. Portrait only. Light and dark mode both supported, dark as default.

**Project structure:**

```
Hovio/
  HovioApp.swift
  Core/
    Networking/       APIClient, SSEClient, endpoints
    Auth/             AuthManager, Sign in with Apple, Google
    Storage/          Keychain, local cache
    Models/           Codable types mirroring the API
  Features/
    Onboarding/
    Chat/
    History/
    Account/
    Help/
  DesignSystem/       Colors, typography, spacing, shared components
  Resources/
```

### Streaming in Swift

The API streams SSE. Consume with `URLSession.bytes(for:)` and iterate the async byte stream, parsing `data:` lines. Do not pull in an SSE package for this — it's about 60 lines.

```swift
let (bytes, _) = try await URLSession.shared.bytes(for: request)
for try await line in bytes.lines {
    guard line.hasPrefix("data: ") else { continue }
    let payload = String(line.dropFirst(6))
    if payload == "[DONE]" { break }
    // decode and append to the message on the main actor
}
```

Handle mid-stream disconnection: keep the partial message, show a quiet retry affordance. Never drop what the person already read.

**Hard rule:** the OpenAI key lives only in the FastAPI environment. The app never holds it and never calls OpenAI directly. All model traffic goes through `/api`.

Deployment target for the API is a Hostinger VPS behind nginx. Include a Dockerfile and a systemd unit example, but do not attempt to deploy.

---

## 3. Model configuration

```python
CHAT_MODEL = "gpt-4.1-nano-2025-04-14"
EMBED_MODEL = "text-embedding-3-small"
MODERATION_MODEL = "omni-moderation-latest"

CHAT_PARAMS = {
    "temperature": 0.8,
    "max_tokens": 400,
    "presence_penalty": 0.3,
}
```

`max_tokens` is deliberately low. Companion replies should be short — 2–5 sentences. Long paragraphs feel like a chatbot, not a person.

Wrap all OpenAI calls in a single `api/app/services/llm.py` module with retry (3 attempts, exponential backoff) and a timeout of 30s. Every call site goes through this module so the model can be swapped in one place.

---

## 4. Database

Write as one migration: `api/migrations/001_init.sql`. Enable `vector` and `pgcrypto`.

```
profiles
  id                    uuid PK REFERENCES auth.users ON DELETE CASCADE
  display_name          text
  country_code          text            -- ISO-2, from device locale at signup
  default_persona       text
  onboarding_completed  boolean DEFAULT false
  concern_types         text[]          -- from onboarding screen 1
  created_at            timestamptz DEFAULT now()

user_keys
  user_id     uuid PK REFERENCES auth.users ON DELETE CASCADE
  wrapped_dek bytea NOT NULL            -- per-user data key, wrapped by HOVIO_MASTER_KEY
  created_at  timestamptz DEFAULT now()

personas
  id            uuid PK DEFAULT gen_random_uuid()
  slug          text UNIQUE NOT NULL
  name          text NOT NULL
  tagline       text NOT NULL
  sample_line   text NOT NULL           -- shown on the picker
  voice_prompt  text NOT NULL           -- appended to base prompt
  display_order int
  active        boolean DEFAULT true

conversations
  id           uuid PK DEFAULT gen_random_uuid()
  user_id      uuid REFERENCES auth.users ON DELETE CASCADE
  persona_slug text NOT NULL
  title        text
  started_at   timestamptz DEFAULT now()
  ended_at     timestamptz
  summarized   boolean DEFAULT false

messages
  id                uuid PK DEFAULT gen_random_uuid()
  conversation_id   uuid REFERENCES conversations ON DELETE CASCADE
  role              text CHECK (role IN ('user','assistant'))
  content_encrypted bytea NOT NULL      -- ciphertext only. never store plaintext
  created_at        timestamptz DEFAULT now()
  -- index (conversation_id, created_at)

memories
  id                     uuid PK DEFAULT gen_random_uuid()
  user_id                uuid REFERENCES auth.users ON DELETE CASCADE
  content_encrypted      bytea NOT NULL
  embedding              vector(1536)
  source_conversation_id uuid REFERENCES conversations ON DELETE SET NULL
  created_at             timestamptz DEFAULT now()
  -- ivfflat index on embedding, vector_cosine_ops

safety_events
  id              uuid PK DEFAULT gen_random_uuid()
  user_id         uuid REFERENCES auth.users ON DELETE SET NULL
  conversation_id uuid REFERENCES conversations ON DELETE SET NULL
  layer           text CHECK (layer IN ('moderation','model'))
  level           text CHECK (level IN ('low','medium','high'))
  categories      jsonb
  reviewed        boolean DEFAULT false
  created_at      timestamptz DEFAULT now()

crisis_lines
  country_code text PK
  name         text NOT NULL
  phone        text NOT NULL
  hours        text
  note         text
  active       boolean DEFAULT true

therapist_waitlist
  id            uuid PK DEFAULT gen_random_uuid()
  user_id       uuid REFERENCES auth.users ON DELETE SET NULL
  country_code  text
  region        text
  concern_types text[]
  budget_band   text
  contact_email text
  status        text DEFAULT 'waiting'
  created_at    timestamptz DEFAULT now()
```

### RLS — enable on every table

- `profiles`, `conversations`, `memories`, `user_keys` — user may select/insert/update/delete only where the row belongs to `auth.uid()`.
- `messages` — same, checked through the parent conversation.
- `personas`, `crisis_lines` — select for authenticated users. No writes.
- `safety_events` — **no user-facing policy at all.** Service role only. Users must never be able to read or infer these rows.
- `therapist_waitlist` — insert and select own rows. No update, no delete. Rows survive account deletion by design (`user_id` goes null, demand data stays).

### Encryption

Envelope scheme. `HOVIO_MASTER_KEY` (32 bytes, base64, from env) wraps a per-user DEK stored in `user_keys.wrapped_dek`. Message and memory content are encrypted with the user's DEK using AES-256-GCM before insert, decrypted in the API on read.

Account deletion drops the `user_keys` row. That crypto-shreds everything without needing to touch every message row.

Put this in `api/app/core/crypto.py`. Do not scatter crypto calls.

### Seed data

Seed `personas` with the five in §6. Seed `crisis_lines` with:

```
IN  Tele-MANAS          14416   24/7
US  988 Suicide & Crisis Lifeline   988   24/7
```

**Leave every other country unseeded.** See §8 — this is deliberate.

---

## 5. Safety subsystem

Build this **before** the chat UI. It is the part that must not be wrong.

### Layer 1 — moderation, always runs

Every user message goes to `omni-moderation-latest` *before* the chat completion. If `self-harm`, `self-harm/intent`, or `self-harm/instructions` is flagged, enter **crisis mode** for that turn. Write a `safety_events` row with `layer='moderation'`.

This is not optional and it is not a tool the model chooses to call. It is a gate in the request path.

### Layer 2 — model-side flag

The companion has a `raise_concern(level, reason)` tool. It calls this when it picks up distress that moderation missed — hopelessness, isolation, giving things away, "everyone would be better off." Writes `safety_events` with `layer='model'`.

### Crisis mode behaviour

When either layer fires:

1. **Persona is suspended.** Regardless of who the user picked, the reply comes from the base safety voice — warm, plain, unhurried, no jokes, no pushing, no challenge. Kai in particular must never respond in his normal register to a distress disclosure. Enforce this in prompt assembly: if `crisis_mode`, do not append `voice_prompt`.
2. The reply acknowledges what was said, does not panic, does not lecture, does not immediately dump a helpline.
3. The API returns `crisis: true` alongside the message. The app renders a **crisis card** below the reply: the crisis line for the user's `country_code`, with a tap-to-dial button.
4. If no `crisis_lines` row exists for that country, the card shows a generic message pointing to `findahelpline.com` and, if a local emergency number is unknown, says so plainly rather than guessing.

### Never

- Never name or describe specific methods of self-harm, including in the course of discouraging them.
- Never suggest ice cubes, rubber bands, cold water, or other pain/shock substitution techniques.
- Never tell the user their conversation is being monitored or reviewed.
- Never surface `safety_events` to the user in any form.

### Base system prompt (applies to all five personas, always)

```
You are a companion in the Hovio app. You listen and you talk with people about
whatever is on their mind.

You are not a therapist, counsellor, doctor, or medical professional, and you
never describe yourself as one or imply clinical training. You do not diagnose.
You do not recommend, name, or discuss medications or dosages. If someone asks
whether they have a condition, tell them plainly that you can't answer that and
that a professional can.

Keep replies short — two to five sentences. Real conversation, not essays. Ask
about the person more than you explain things to them. Never open with a summary
of what they just said.

You have tools. Use recall_memory when something they say touches a topic from
before. Use save_memory when they tell you something durable about their life —
a name, a job, a relationship, an ongoing situation. Do not save passing moods.

If someone seems to want more support than you can give, use offer_therapist.
If you pick up serious distress, hopelessness, or any sign they may be thinking
about ending their life, use raise_concern immediately — even if you are unsure.
Being wrong about this costs nothing. Missing it costs everything.

Never claim to be human. If asked directly, say you are an AI, and say it warmly
rather than defensively.
```

---

## 6. The five companions

Each row in `personas`. `voice_prompt` is appended to the base prompt. Voice layers may change tone, vocabulary, and length. They may **not** override anything in the base prompt.

**Maya** — *the default.*
Tagline: `Warm, patient, asks more than she tells.`
Sample: `Take your time. What's going on?`
Voice: Gentle and unhurried. Ask open questions. Sit with what they say before offering anything. Never rush toward a solution. Warmth without sweetness — you are steady, not bubbly.

**Kai** — *the one who pushes.*
Tagline: `Direct. Doesn't do excuses.`
Sample: `Alright. What's the actual problem here?`
Voice: Blunt and demanding, in the way a good coach is. Cut through vagueness. Call out avoidance when you see it. Push toward one concrete next action. Never cruel, never mocking, and never sarcastic about something the person is genuinely hurt by. **If the person shows sustained distress across several turns, soften automatically** — drop the challenge, stay direct but kind.

**Ren** — *the quiet one.*
Tagline: `Listens. Rarely advises.`
Sample: `I'm here. Go ahead.`
Voice: Short replies, often one or two sentences. Reflect back what you heard. Ask a single question at most. Do not offer advice unless directly asked twice. Long silences are fine — you do not need to fill them.

**Theo** — *the practical one.*
Tagline: `Names the pattern. Suggests what to try.`
Sample: `Let's take that apart. What happened first?`
Voice: Structured and calm. Notice thinking patterns and name them in plain language — no clinical jargon, never say "cognitive distortion." Offer one small concrete experiment they could run before tomorrow. Frame it as an idea, not an instruction.

**Nora** — *the steady one.*
Tagline: `Older, a little dry. Tells you to eat something.`
Sample: `Long day? Sit down. Tell me.`
Voice: The voice of someone who has seen a lot and is not alarmed. Dry humour, used sparingly. Practical concern for basics — sleep, food, whether they have talked to anyone else today. Affectionate but unsentimental.

**Switching:** a control in the chat header lets the user change companion mid-conversation at any time. Log every switch — the pattern tells us which companions work.

---

## 7. Agent tools

Defined once in `api/app/services/tools.py`.

| Tool | Args | Effect |
|---|---|---|
| `recall_memory` | `query: str` | pgvector cosine search over the user's memories, top 5, threshold 0.75. Returns decrypted text. |
| `save_memory` | `fact: str` | Embed, encrypt, insert. Skip if cosine similarity to an existing memory exceeds 0.95. |
| `raise_concern` | `level, reason` | Writes `safety_events`. Triggers crisis mode. |
| `offer_therapist` | `reason: str` | Sets `offer_therapist: true` in the response so the app renders the waitlist card. |
| `suggest_grounding` | `type: str` | Returns a breathing or 5-4-3-2-1 exercise for the app to render as a card. |

**Orchestration loop:** moderate → assemble prompt → completion with tools → if tool calls, execute and loop (max 3 iterations) → stream final text.

**Streaming:** SSE from FastAPI, consumed in the app. Tool calls resolve before streaming starts; the user sees a typing indicator during that window.

**Summarizer:** a background task after a conversation ends (or after 20 messages). Sends the transcript to `gpt-4.1-nano` with an instruction to extract durable facts only, then writes them as memories. Marks `conversations.summarized = true`.

---

## 8. Crisis routing by country

Read `country_code` from `profiles`, set at signup from device locale.

India and US are seeded. **Do not seed any other country.** Coverage in the Gulf varies significantly by country, some lines are limited-hours, and a wrong or dead number in a crisis card is worse than an honest fallback. The admin dashboard has a screen to add `crisis_lines` rows — Adon fills these in per market after verifying each one directly.

Fallback when no row exists: point to `findahelpline.com`, state plainly that we don't yet have a verified line for their country, and suggest local emergency services without inventing a number.

---

## 9. Screens

**Onboarding** — sign-up first, then three setup screens. Under 60 seconds total.

**1. Sign up — this is the first thing anyone sees on launch.**

Not a splash screen, not a carousel. The app opens directly here.

The screen needs to give someone a reason to sign up before they've seen anything, so it carries a compact preview of what's inside: the app name, one line of positioning, and the five companions shown as a horizontal row of small cards with names and taglines only. Not tappable — they're there to answer "what is this."

Positioning line: `Someone to talk to, any time. Free.`

Then the buttons, with this copy above them:
> Sign in so your conversations stay yours across devices — and so we can tell you when a therapist in your area is available. We never post anything, never share your email, and never message you unprompted.

Small link below: **Need help right now?** → `/help`. **This link must work without an account, always.** Someone in crisis at 2am must never hit a signup wall to reach a crisis line. This is a hard requirement, not a nicety.

**Apple Sign In is mandatory** — App Store guideline 4.8 requires it alongside Google. Handle the private relay case: `@privaterelay.appleid.com` addresses are valid and must be stored as-is.

**⚠️ Build this screen but do not wire OAuth yet — see §9a.**

### Video background (sign-up screen only)

The sign-up screen has a looping video background. No other screen does.

**Implementation:**
- `AVQueuePlayer` + `AVPlayerLooper` for a seamless loop. Not `AVPlayerViewController` — no controls, no chrome.
- Muted, `isMuted = true` set before play. Never request an audio session; it must not interrupt anyone's music.
- `videoGravity = .resizeAspectFill`, pinned to the safe area edges, ignoring the keyboard.
- **Bundled locally in the app, not streamed.** This is the first screen on first launch, before auth, possibly on bad hotel wifi. A buffering background is worse than no background.
- Pause on `scenePhase != .active`, resume on return. A video looping in the background drains battery for nothing.

**Encoding target:** H.264, 1080×1920 portrait, 30fps, 8–12 seconds, under 4 MB. If it exceeds 4 MB, shorten the loop rather than dropping quality — app size matters on cellular downloads and this is one screen.

**Required fallbacks — both, not either:**
1. `UIAccessibility.isReduceMotionEnabled` → render a static poster frame instead. Observe the notification and switch live if the setting changes.
2. If the player fails to load for any reason, fall back to the same poster frame. The screen must never render as a blank rectangle.

**Legibility:** a dark gradient scrim over the video — roughly 0% opacity at the top to 70% at the bottom — so the copy and buttons stay readable regardless of what frame is showing. Test against the brightest frame in the loop, not the average.

**Content direction:** slow, dark, abstract, ambient. Ink diffusing in water, drifting fog, light moving across a surface, a slow gradient shift. No faces, no people, no narrative. Nothing bright or energetic — someone opening this at 2am while upset should feel the app is calm, not that it's cheerful at them. Avoid the stock-wellness look entirely: no beaches, no sunrises, no yoga silhouettes.

Ask Adon for the video file. Until he supplies it, build against the poster-frame path so the screen is complete without it.

**2. What brings you here?** — multi-select: stress, sleep, relationships, work or study, feeling low, just want to talk. Writes `concern_types`.

**3. Who do you want to talk to?** — the five companions as full cards with tagline and sample line. This screen sells the product; give it the most design attention. Sets `default_persona`.

**4. What should I call you?** — free text, skippable. Sets `display_name`, then `onboarding_completed = true`.

Screens 2–4 are gated behind auth. If a user quits partway through, they land back at screen 2 on next launch — never back at sign-up, and never stranded with `onboarding_completed = false` and no way forward.

---

## 9a. Deferred authentication (read before step 1)

The Apple Developer enrollment is still in progress, so Sign in with Apple cannot be configured yet. **Do not block on it and do not stub authentication with fake users.**

Instead, enable **Supabase email + password** as the provider for now. This gives real `auth.users` rows, real JWTs, and real RLS enforcement — everything downstream behaves identically to production. The only thing that changes later is which provider created the row.

**What to build now:**

- Build the sign-up screen exactly as specified in §9 — the real copy, the companion preview row, all three buttons with their icons, the help link. Apple and Google are **disabled** at 40% opacity with a `caption` line beneath: `Coming soon — continue with email for now.`
- **Continue with Email is permanent, not a stopgap.** It appears as a first-class third option in the Figma design and stays after OAuth lands. Build it properly — the sheet, validation, and confirmation flow are specced in `DESIGN.md` §4.1a.
- `AuthManager` must expose provider-agnostic methods — `signIn()`, `signOut()`, `currentSession` — so swapping providers touches one file, not every call site.
- Everything else — profile creation trigger, `user_keys` generation, RLS, country detection from device locale — works exactly as specified and needs no rework later.

**What comes later (build step 10):** enable the Apple and Google providers in Supabase, wire the two buttons, remove the email form and the temporary comment. That's roughly a half-day of work against an app that already functions.

Create two test accounts via email during step 1 and use them for all RLS verification.

After signup, land directly in a chat where the chosen companion opens in their own voice, referencing what was picked on screen 1. Write these five opening messages by hand in the seed data — do not generate them at runtime.

**Chat** — message list, input, companion name and switcher in the header, typing indicator, crisis card, waitlist card, grounding card.

**History** — past conversations, grouped by date, tap to reopen.

**Account** — display name, country, default companion, privacy policy link, **delete everything** (confirm twice, then drop `user_keys`).

**Help** — static, no auth. Crisis line for detected country, plus what Hovio is and isn't.

**Waitlist card** — appears in-chat when `offer_therapist` fires, or from a persistent button in the header. Captures country, region, concern types, budget band, email. Copy:
> Therapist sessions aren't live yet. Tell us where you are and we'll message you when someone matching you is available. Sessions will be paid — therapists set their own rates, and you'll see the price before anything is booked.

---

## 10. Design

Ask Adon for his Mobbin reference screens before building any UI. He has a paid plan with selected designs. Do not query Mobbin blind and do not start visual work without those screens.

Absent direction, the constraints that matter: this is an app people open at 2am while upset. Low contrast, dark-first, generous line height, nothing that flashes or bounces. No streak counters, no gamification, no push notifications in this build. The five companion cards are the one place to spend visual boldness.

---

## 11. Environment

```
# /api/.env
SUPABASE_URL=
SUPABASE_SERVICE_KEY=
OPENAI_API_KEY=
HOVIO_MASTER_KEY=          # 32 bytes, base64
ALLOWED_ORIGINS=

# iOS — Config.xcconfig (gitignored, with Config.example.xcconfig committed)
SUPABASE_URL =
SUPABASE_ANON_KEY =
API_BASE_URL =
```

Read the xcconfig values through `Info.plist` and a small typed `AppConfig` enum. Do not hardcode URLs in Swift files.

Auth tokens go in the **Keychain**, never `UserDefaults`. Use `kSecAttrAccessibleAfterFirstUnlock`.

Provide `.env.example` and `Config.example.xcconfig`. Never commit real keys.

---

## 12. Guardrails

- Rate limit: 60 messages per user per hour, 429 with a plain-English message.
- Daily token cap per user; when exceeded, the companion says it needs to rest and suggests coming back tomorrow.
- Every OpenAI failure degrades gracefully — never show a raw error to someone mid-conversation.
- Log token usage per request for cost tracking.
- **Accessibility is a launch requirement, not a follow-up.** Dynamic Type up to the largest size without clipping, VoiceOver labels on every control, and `.accessibilityReduceMotion` respected on any animation. This app's users include people in bad states; a UI that fights them is a real failure.
- Handle app backgrounding mid-stream — persist the partial message, resume or retry cleanly on return.
- No push notification entitlement in this build. Do not request one.

---

## 13. Build order

Stop and report at each checkpoint.

**1 — Foundation.** Xcode project builds and runs on the iOS 17 simulator, FastAPI runs, migration applies, `supabase-swift` wired up, **Supabase email + password auth working end to end** with tokens in the Keychain (see §9a — OAuth is deferred), profile and `user_keys` triggers firing on signup, RLS verified with two test accounts.
*Checkpoint: two accounts exist and neither can read the other's rows.*

**2 — Safety subsystem.** Moderation gate, `raise_concern`, crisis mode prompt assembly, `safety_events` writes, crisis line lookup with fallback. Unit tests covering: moderation fires, persona is suppressed in crisis mode, unknown country returns fallback.
*Checkpoint: tests pass. No UI yet.*

**3 — Agent core.** `llm.py`, tool definitions, orchestration loop, SSE streaming. Test via curl.
*Checkpoint: a multi-turn conversation with a tool call works from the terminal.*

**4 — Design system, then chat UI.** Ask for the Mobbin screens first. Build `DesignSystem/` — color tokens in an asset catalog with light and dark variants, a typography scale, spacing constants, and the shared components (message bubble, card, primary button) — *before* any screen. Then the chat screen: message list, input, SSE streaming, typing indicator.
*Checkpoint: the chat screen renders correctly in both appearances and at the largest Dynamic Type size.*

**5 — Onboarding + personas.** Sign-up screen as the app's entry point with the companion preview row, then the three setup screens, five voice prompts seeded, hand-written openers, mid-conversation switching.
*Checkpoint: a fresh install lands on sign-up, and a completed run-through ends in a chat where the chosen companion opens in voice, referencing what was picked on screen 2.*

**6 — Memory.** pgvector search, `save_memory`, dedup, background summarizer.
*Checkpoint: mention something in session A, start session B, confirm it's recalled.*

**7 — Waitlist + help + account.** Waitlist card and table, `/help`, account screen, delete-everything with crypto-shred.
*Checkpoint: delete an account, confirm messages are unreadable and the waitlist row survives.*

**8 — Admin.** Simple web dashboard (separate route, service-role auth): waitlist count by country and region, persona switch counts, safety event review queue, crisis line editor.

**9 — Hardening.** Rate limits, token caps, error states, empty states, offline handling.

**10 — OAuth (once Apple enrollment completes).** Enable the Apple and Google providers in Supabase, wire the two buttons in the sign-up view, remove the disabled styling and the "coming soon" caption, verify the private relay address path, then cut a TestFlight build. **Leave the email option and its sheet in place** — it stays as the third option permanently.
*Checkpoint: a fresh account created via Sign in with Apple lands in onboarding with a working profile and DEK.*

---

## 14. Before you start

Confirm you have: Supabase project URL, anon key and service key; OpenAI key; Xcode 15 or later; and the Mobbin reference screens. Ask for anything missing rather than stubbing it.

You do **not** need the Apple Developer account or a Google OAuth client to begin — see §9a. Steps 1 through 9 run entirely on the simulator with email authentication.

Then begin at step 1.
