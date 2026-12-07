class_name CloudConfig
extends RefCounted
## Where online accounts live: a Supabase project (see docs/ONLINE_ACCOUNTS_SETUP.md).
##
## Both values come from the project's Settings > API page. The publishable (anon) key is
## meant to be in the game: it only allows what the database's row-level security rules
## allow (each player can read and write their own progress, nothing else). Leave them
## empty and online accounts stay switched off; everything else works as before.

const SUPABASE_URL := "https://jhakxxwazfxosxietvyg.supabase.co"
const SUPABASE_ANON_KEY := "sb_publishable_4Owj1aIQMa10i-0E3NNkNQ_KmrW7Ha2"
