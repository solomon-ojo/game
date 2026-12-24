# Christmas games

A live game for an online church service. People join on their phones, play three games (a quiz, guess the emojis, complete the carol), and each winner spins a prize wheel.

| Page | Who it is for |
|---|---|
| `/` | Players, on their phones |
| `/host` | You. Share this screen in the call |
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

1. Open `/host`, type your host code and share your screen.
2. People scan the code or type the link, then enter their name.
3. Keep pressing the yellow button. The space bar works too.
4. Winners press SPIN on their own phones.

**Start over** on the host screen clears all players and scores, so use it after a practice run.

## How it is built

Plain HTML and JavaScript with no build step. Supabase holds the questions, checks the answers and keeps the scores, so players can't see an answer before it is shown. Screens update through Supabase Realtime and also check for changes every few seconds in case the connection drops.

## Try it on your computer

`npm install`, then `npm run dev`, then open http://localhost:3333/host. This uses a temporary local database and prints a host code.
