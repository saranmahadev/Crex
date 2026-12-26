# 5. Calls are a peer-to-peer mesh

Audio and video go directly between phones over WebRTC. There is no media
server and no TURN relay, so some pairs of networks cannot connect; the app
says so and bidding carries on. Supabase controls the call: who is on it,
what the auctioneer allows and the signalling.

- **Signalling** goes through a database function that checks both people, then
  `realtime.send`s to a private topic only the recipient may read. Nothing about
  a connection is kept in our tables, and a sender cannot be forged.
- **One offerer per pair** (the smaller user id), so two offers never collide.
  The other side asks for an ICE restart instead of making one.
- **Ten people**: the auctioneer and nine others. A team takes a watcher's place.
- **Moderation is cooperative.** A muted phone switches its own microphone off,
  and the other phones also stop playing it. A tampered app could still send.
- Participants in a mesh can learn each other's IP address.
