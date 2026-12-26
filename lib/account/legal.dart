/// Draft texts. They describe what the app does; have them reviewed before
/// the app is published.
library;

const appVersion = '1.0.0-rc.1';

const privacyPolicy = <(String, String)>[
  (
    'What Crex keeps',
    'Your name and email address, your password in a scrambled form, the auctions you create or join, what happens in them, and the player details and photos an auctioneer adds.',
  ),
  (
    'Who sees it',
    'People in an auction see names, teams and results. Your watchlist, target prices and notes are private to your team. A player photo can be opened by anyone who has its link.',
  ),
  (
    'Where it is kept',
    'With Supabase, our database provider. There are no advertisements, tracking or payments in Crex.',
  ),
  (
    'Calls',
    'Voice and video go straight from phone to phone, encrypted, and are not recorded or kept by Crex. Because the connection is direct, people on a call can learn your network address.',
  ),
  (
    'On your phone',
    'Your sign-in and settings. Start reminders are set on the phone itself.',
  ),
  (
    'Deleting',
    'Delete your account from your profile. Your name, email and notes are removed. Finished auctions stay, so other teams keep their results.',
  ),
];

const termsOfUse = <(String, String)>[
  (
    'Crex Points',
    'Crex Points only keep score in an auction. They are not money and cannot be bought, sold, exchanged or cashed out.',
  ),
  (
    'Your content',
    'Add only names and photos you have the right to use, and nothing unlawful or abusive.',
  ),
  (
    'The auctioneer',
    'The auctioneer runs the room and decides its results. Crex does not settle disputes between players.',
  ),
  ('No promise', 'Crex is provided as it is. It may be unavailable at times.'),
];
