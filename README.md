# Midnight Sync

A small, offline-friendly relationship and shared-planning app.

## Use it

- Open the hosted app at <https://hopemutheu733-cmd.github.io/Midnight-Sync/>.
- To use the download, unzip the bundle and open `index.html` in a browser.
- On the hosted HTTPS site, use your browser's **Add to Home Screen** option to install it.
- Use **Export JSON backup** in the app to save or move your data.

## Turn on private sharing

By default, entries stay in the current browser on the current device. Cloud sharing is
optional and starts only after you connect a Supabase project and create or join a room.

1. Create a Supabase project at <https://supabase.com/>.
2. In its SQL Editor, run all of [`supabase-schema.sql`](supabase-schema.sql).
3. In Supabase **Authentication → URL Configuration**, allow the app URL
   `https://hopemutheu733-cmd.github.io/Midnight-Sync/` as a redirect URL.
4. In Midnight Sync, enter the project's URL and its **publishable/anon** key. Never use
   a service-role or secret key in the app.
5. Email yourself a sign-in link, then create a room. Create an invite code and share it
   privately with your partner.
6. Your partner uses the same project URL/key, signs in with their own email, and joins
   with the invite code. Choose **Me** on your device and **Him** on your partner's so
   check-ins and activity labels are attributed correctly. Each room permits two members;
   invites expire after seven days and work once.

Creating a room uploads the current browser's app data. Joining a room replaces the
joining device's current app data, so export a JSON backup first if you want to keep it.
Both room members can see and change all shared app data, including notes and photos.
Room data is protected by Supabase sign-in and row-level security. Changes made at the
same time may overwrite one another because the app syncs one shared state document.
Cloud sign-in and syncing need an internet connection; without it, this device keeps
working with its locally saved data.

The photo prompt offers low-pressure ideas; choose **Take a photo together** to open
your device camera (where supported), or add an existing picture to the collage. The
download bundle includes app files and images, not your saved entries.
