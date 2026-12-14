# Huddle: Together

A campus community app for finding people through forums and smaller Huddles.

## What the app does

- Welcome, university email sign-up, login, and email confirmation through Supabase.
- Onboarding for a first name, username, bio, photo, interests, and goals.
- Home, Discover, Huddles, and Profile.
- Editorial conversation starters and real Huddle communities.
- Forums students can create, join, post in, like, comment on, share, and report.
- Forum posts are anonymous on screen. The account stays attached for editing and review.
- Delete Account still calls the existing delete-account function.

## Setup

`Supabase.plist` is in the repo so a teammate can run the app against the shared project. It holds the project URL and the publishable key. The secret key stays out of GitHub.

Run these files in the Supabase SQL editor, in order, on the existing project:

1. `supabase/migrations/20261210_profile_first_name.sql`
2. `supabase/migrations/20261211_starter_content.sql`
3. `supabase/migrations/20261211_forums.sql`

Those files add a first name, starter Huddles, editorial prompts, and forums. They do not create fake students or fake activity.

Reports are saved in `public.reports` for review.
