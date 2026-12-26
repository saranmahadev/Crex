# Voice and video calls

Screens: `specs/design/call/`. `[?]` needs real phones or the live server.

## Starting and joining
- [x] CALL-1 Only the auctioneer starts and ends the call, while the auction is in the lobby or live. Finishing or cancelling ends it.
- [x] CALL-2 The auctioneer picks the mode (Voice first by default), whether teams join muted, cameras are allowed and watchers may join.
- [x] CALL-3 The auctioneer and enabled members can join; others cannot. Watchers only if allowed.
- [x] CALL-4 At most 10 people. A team or the auctioneer takes the latest watcher's place.
- [x] CALL-5 Before joining: mic and camera choice, an estimate of data use and an echo warning.
- [x] CALL-6 Without the microphone permission, join to listen or open the settings.
- [x] CALL-7 Teams are told the call started and can bid with or without it.

## On the call
- [x] CALL-8 The live screen keeps the Bid button, with the call above it; the call screen has a Bid button too.
- [x] CALL-9 Voice first sends only the speaker's camera; Balanced sends the speaker larger than the rest; All cameras sends everyone clearly. Audio never depends on the mode.
- [x] CALL-10 The speaker is chosen by one phone for all: after 500 ms of speech, held for 1 s.
- [x] CALL-11 Video follows the network per connection: down quickly, up slowly, off when very poor.
- [x] CALL-12 "Save data" makes others send you only the speaker's picture.
- [x] CALL-13 Data used is measured from connection statistics, never estimated.
- [x] CALL-14 Leaving releases the camera and microphone.

## Auctioneer controls
- [x] CALL-15 Mute one or all, turn a camera off, block and allow a mic or camera.
- [x] CALL-16 Ask someone to speak; their mic stays off until they switch it on.
- [x] CALL-17 Remove someone and let them back in.
- [x] CALL-18 Raise and lower a hand.

## Connection and safety
- [x] CALL-19 Signals reach only their recipient, from a verified sender, within one call.
- [x] CALL-20 Only STUN servers are configured; no relay.
- [x] CALL-21 One connection per person; a rejoin replaces it; early candidates are kept until usable.
- [x] CALL-22 A dropped connection restarts ICE; after two tries the screen says who cannot be reached.
- [x] CALL-23 Opus mono around 24 kbps with silence suppression and error correction.
- [?] CALL-24 Two to ten real phones hear and see each other on Wi-Fi and mobile data.
- [?] CALL-25 The call continues with the screen off or the app in the background (Android).
- [?] CALL-26 A 3 to 6 hour call without growing memory, overheating or draining too fast. If heat is a problem, send one small stream.
- [?] CALL-27 Speaker, earpiece, Bluetooth and camera flip.
