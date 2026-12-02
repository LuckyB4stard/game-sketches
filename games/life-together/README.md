# Life Together

A co-op life game for two, each on their own phone. Based on the design doc
"Pravila društvene igre – radna verzija". The rules run on the server:
`server/src/games/life-together.ts` (all numbers and cards are there).

## How a game goes

1. **Lobby**: one player creates a room and shares the link. Exactly 2 players.
2. **First job**: each player picks one of 3 starter jobs (free).
3. **8 periods** (27–30, 30–35, … 60–65). Each period:
   - **Start**: salaries × years go into the shared purse, minus living costs
     (2/yr), rent (2/yr if you don't own a home) and kids (2/yr each).
     Energy: +2 rest, minus job stress, plus hobby/pet bonuses, minus kids.
     Shared hobby gives its closeness. **Unexpected event #1**.
   - **Play** (both at the same time, in any order):
     - Personal decks (career, learning, hobby, travel): tap one, see 3
       cards, take one or skip. Paid from your own 4 time units.
     - Shared decks (home, family, trips, hobby for two): one player opens
       a deck, either proposes a card, the other agrees or says no. Paid
       from the 4 shared time units.
     - Each deck can be drawn once per period (per player for personal).
   - **End**: both tap *End period*. **Unexpected event #2**, then the
     end-of-period bookkeeping (below), trips become keepsakes, next period.
4. **At 65**: score = stability + closeness. The life story (keepsakes and
   memories by age) is shown.

## Answers to the doc's open questions

1. **Turn order**: event at the start, free simultaneous play, event at the
   end. No fixed turn order – each phone acts whenever it likes; the server
   resolves actions one at a time.
2. **Time**: personal cards cost your personal pool, shared cards the shared
   pool. No borrowing between pools. Cards you can't afford are shown greyed
   with the reason. Unused personal time is simply lost; 2+ unused shared
   time costs 1 stability.
3. **Income**: yearly salary × years in the period (3 for period I, else 5),
   paid at the start of the period. A new job pays from the next period.
4. **Energy**: 0–10, start 7. +2 per period, jobs drain 0–3 per period,
   hobbies/pets/shared hobbies refill, kids drain 1–2. Changing jobs and
   learning cost energy; travel restores it. 0 energy at the end of a
   period = burnout, -1 stability.
5. **Stability**: + from cards (wedding, baby, home...), per period from
   home (1–3), kids at home (+1 each), some shared hobbies, closeness 7+
   (+1). − for saying no to a proposal (1), skipping opened shared cards
   (1), 2+ unused shared time (1), closeness 2 or less (1), burnout (1),
   debt (2).
6. **Closeness**: 0–10, start 5. Trips, shared hobbies and family cards
   raise it. It drops by 1 every period ("everyday life") and by 1 more if
   you did nothing together. Some solo trips and events lower it.
7. **Overlapping consequences**: a baby (planned or surprise) gives both
   parents 1 less personal time next period (parental leave), costs money
   per year and energy per period while the child is at home (4 periods).
8. **Active decisions**: job, personal hobby, home, shared hobby and pet
   stay active until replaced. Replaced ones move to memories/keepsakes.
   Homes are sold for 75% of their price when you move.
9. **Scoring**: stability + closeness. Memories and keepsakes are shown,
   not scored.

## Testing tips

- Two browser tabs: add `&p=2` to the second tab's link.
- Debug (PC only): `-- --view=state.json --shot=out.png` renders a saved
  view and saves a screenshot; `--join=ABCD` joins a room without a link.
