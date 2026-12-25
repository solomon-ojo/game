# AGBC Christmas Games

A live game for an online church service. People join on their phones, play three games (a quiz, guess the emojis, complete the carol), and each winner spins a prize wheel.

| Page | Who it is for |
|---|---|
| `/` | Players, on their phones |
| `/host` | You. The dashboard: share this screen in the call |
| `/edit` | You. Change questions and prizes. It shows the answers, so don't share it |

## Put it online

1. **Supabase:** create a project, open **SQL Editor**, paste in all of `supabase/setup.sql` and press **Run**. It prints your **host code**. Keep it private.
2. **Connect the site:** put your Project URL and publishable key in `public/config.js`:
   ```js
   window.CFG={url:'https://YOUR-PROJECT.supabase.co',key:'sb_publishable_...'};
   ```
   These two are safe to be public. Never put the secret key or your host code in this repository.
3. **Vercel:** choose **Add New > Project**, import this repository and press **Deploy**. Every later push updates the site.

Try it with two or three phones before the service.

## On the day

1. Open `/host`, type your host code and share your screen. This is the dashboard.
2. Press **Show the join screen**. People scan the code or type the link, then enter their name.
3. On the dashboard, press **Play** on any game, in any order. During a game, keep pressing the yellow button (the space bar works too).
   The question and its answers stay hidden until you start the clock, then appear together after 3, 2, 1. Long questions get extra seconds.
4. Each game ends with a winner and a leaderboard. The winner spins that game's wheel by pressing SPIN on their own phone. All games share one gift list, set on `/edit`. Every gift has the same chance and can be won 2 times before it comes off the wheel.

A right answer is worth 1000 points at once, falling to 500 at the end of the clock. If two players have equal points, the shorter total time on right answers wins.

Only the dashboard shows the leaderboards. Each player sees their own position. If a player closes the page, opening the link again in the same browser puts them straight back in.

**Start over** clears all players and scores, so use it after a practice run. Everyone who won stays in the **Winners list** on the dashboard, which you can copy.

On `/edit` you can tick **I decide when to show each answer** for a game. The clock still counts, but the answer waits for the host, which suits questions you want to discuss. A question can have 2 to 5 answers and a picture from `public/img`.

With **Players type the answer** ticked (on for the emojis), players see no options. When the clock stops, the host sees what everyone typed and taps who is right. Everyone else is wrong, and points depend on when each answer was sent. **Hide names on this screen** keeps the list off a shared screen, so it can be marked from `/host` on a phone instead.

When a game ends, SPIN shows on the winner's phone and on the host screen, and either can press it. The **Spin the wheel** card on the dashboard is for questions asked out loud: pick a player, type a name, or leave it empty.

## Updating

After changing `supabase/setup.sql`, run the whole file again in the Supabase SQL Editor. Your questions, gifts and host code are kept. `public/old` holds the previous version of the pages. The site uses it only until the new `setup.sql` has been run.

After changing the pages, raise the number in `public/build.txt`. Phones and the dashboard that are already open then load the new version by themselves between games.

## How it is built

Plain HTML and JavaScript with no build step. Supabase holds the questions, checks the answers and keeps the scores, so players can't see an answer before it is shown. Screens update through Supabase Realtime and also check for changes every few seconds in case the connection drops.

## Try it on your computer

`npm install`, then `npm run dev`, then open http://localhost:3333/host. This uses a temporary local database and prints a host code.
