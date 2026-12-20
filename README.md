# NeroxChat — STARSHIP edition

Static web app for GitHub Pages. Includes the existing Supabase chat MVP plus the STARSHIP virtual wallet, promo redemption, gift catalog, sending gifts to friends, gift display in profiles, and transaction history.

## Deploy

Upload the **contents** of this folder to the root of your GitHub repository (not the enclosing `neroxchat_release` folder). Keep `index.html`, `assets/`, `manifest.webmanifest`, and `sw.js` together.

## Supabase setup

The STARSHIP database migration has already been applied to the connected Supabase project `qzzrzuadrehfhevgsmgk`. The included `supabase_starship_migration.sql` is a reference copy; do not re-run it unless you know why.

Promo code `zolo` grants 300 virtual stars once per account. Gifts deduct the listed virtual-star price atomically on the server. No real-money payments are connected; the purchase option is intentionally informational only.

## Test

1. Sign in with an existing account.
2. Open STARSHIP and redeem `zolo` once; balance should become 300.
3. Add a second account as a friend.
4. Choose that friend and send a gift. The recipient should see it in their profile.
5. Redeeming `zolo` again on the same account must be rejected.

The app has not yet been end-to-end tested in two separate browser accounts. Keep the Supabase publishable key in the frontend only; never put a service-role or secret key in this repository.


## Instant friend add update

The updated frontend uses the Supabase RPC `nerox_add_friend` to add both users mutually and create their shared conversation immediately (no pending request / acceptance step). Before deploying the updated `index.html`, run `instant_friends_migration.sql` once in Supabase SQL Editor. This is additive: it creates/replaces one function and does not drop tables or delete existing data. Existing friend-request and STARSHIP flows remain in the project.
