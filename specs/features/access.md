# Access rules

Authorization is enforced in the database with row level security. The app never decides who may do what.
Room roles (auctioneer, bidder) arrive with rooms in Phase 2.

## Profiles
- [x] ACCESS-1 Every new account gets a profile with its name, email and creation time.
- [x] ACCESS-2 A signed-in user can read only their own profile.
- [x] ACCESS-3 A user can change their own name and picture, and the name cannot be blank.
- [x] ACCESS-4 A user cannot change another profile, or their own ID, email or creation time.
- [x] ACCESS-5 A signed-out visitor can read and change nothing.
- [x] ACCESS-6 Users cannot insert or delete profiles directly.
