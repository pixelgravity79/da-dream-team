class_name CloudConfig
extends RefCounted
## Where online accounts live: a Supabase project (see docs/ONLINE_ACCOUNTS_SETUP.md).
##
## Both values come from the project's Settings > API page. The anon (public) key is
## meant to be in the game: it only allows what the database's row-level security rules
## allow (each player can read and write their own progress, nothing else). Leave them
## empty and online accounts stay switched off; everything else works as before.

const SUPABASE_URL := ""
const SUPABASE_ANON_KEY := ""
