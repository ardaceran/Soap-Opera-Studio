-- 014: a character can be described in the user's own words instead of a preset role
-- ("Charming, but hiding something"). The text already fits characters.role; this only
-- caps its length, because it goes into every prompt.
-- Run once in the Supabase SQL Editor (schema.sql already contains it for new projects).

alter table public.characters drop constraint if exists characters_role_length;
alter table public.characters add constraint characters_role_length
  check (char_length(role) <= 120) not valid;
