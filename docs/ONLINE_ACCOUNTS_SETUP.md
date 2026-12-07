# Turning on online accounts (for a parent)

The game's online accounts (sign in with a username and password, with trophies and stats
saved online) need a free **Supabase** project. The game already has the code; it stays
hidden until the project exists. It takes about 5 minutes.

## What gets stored

- A made-up sign-in address per account (`username@players.beaniemasters.example.com`):
  nobody needs a real email, and no emails are sent.
- The password is handled by Supabase (stored scrambled); the game never saves it.
- Each account's player name, face choice, trophies and stats.
- Security rules let each account read and change only its own row.

## Steps

1. Go to <https://supabase.com>, sign up (free plan) and click **New project**.
   - Name: `beanie-masters`. Pick the region closest to you.
   - It asks for a database password: save it somewhere safe. The game doesn't need it.
2. When the project is ready, open **Authentication → Sign In / Providers → Email**:
   - Keep **Email** turned on.
   - Turn **Confirm email** **off**. The sign-in addresses are made up, so confirmation
     emails could never arrive.
   - Make sure **Allow new users to sign up** is on.
3. Open the **SQL Editor**, paste this, and click **Run**:

   ```sql
   create table public.progress (
     user_id uuid primary key references auth.users(id) on delete cascade,
     name text not null default '',
     avatar int not null default 0,
     data jsonb not null default '{}'::jsonb,
     updated_at timestamptz not null default now()
   );
   alter table public.progress enable row level security;
   create policy "read own progress" on public.progress
     for select using (auth.uid() = user_id);
   create policy "add own progress" on public.progress
     for insert with check (auth.uid() = user_id);
   create policy "update own progress" on public.progress
     for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
   ```

4. Open **Project Settings → API** and copy two things:
   - **Project URL** (looks like `https://abcdefgh.supabase.co`)
   - The **anon public** key (a long text starting with `eyJ`)

   These two are meant to be inside games and apps, and the security rules above protect
   the data. **Never share the `service_role` key** or the database password.

5. Give those two values to whoever updates the game. They go into
   `scripts/systems/cloud/cloud_config.gd`:

   ```gdscript
   const SUPABASE_URL := "https://abcdefgh.supabase.co"
   const SUPABASE_ANON_KEY := "eyJ..."
   ```

   After the next deploy, the "Who's playing?" screen shows **CREATE ACCOUNT** and
   **SIGN IN**.

## Testing without Supabase

`tests/cloud_mock_server.py` is a small stand-in for the Supabase endpoints:

```sh
python3 tests/cloud_mock_server.py 18765 &
godot --headless -s tests/cloud_test.gd -- --port=18765
```
