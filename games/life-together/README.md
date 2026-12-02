# Life Together

A co-op life game for two, each on their own phone. Based on the design doc
"Pravila društvene igre – radna verzija". The rules run on the server:
`server/src/games/life-together.ts` (all numbers and cards are there).

## Design docs

- Original doc "Pravila društvene igre – radna verzija" (answered below).
- Review 1: `review-1-pocetna-pravila.md` (the new starting rules) and
  `review-1-decisions.md` (how the game fills in its open points and edge cases).
  Where they differ from the older answers below, review 1 wins.

## How a game goes

1. **Lobby**: one player creates a room and shares the link. Exactly 2 players.
2. **Setup**: each player enters age (18–45), profession, position, career
   level, ambition, and secretly splits 100% across five life-vision categories.
   Either player sets the shared starting year.
3. **Five-year periods** until the younger partner is 65 (the last period is
   3–7 years). Each period:
   - **Start**: salaries (pensions after 65) go into the shared purse, minus
     living costs, rent and kids. Energy: +2 rest, minus job stress, plus
     hobby/pet bonuses, minus kids. **Unexpected event #1**.
   - **Play** (both at the same time, in any order):
     - Personal decks (career, skills, hobby, travel): 4 personal time each,
       each deck once per period.
     - Shared decks (home, family, trips, hobby for two): 8 shared time, each
       deck twice per period. One proposes, the other agrees or says no
       (no penalty for no).
   - **End**: both tap *End*. **Unexpected event #2**, bookkeeping, retirements.
4. **End**: three results – stability, closeness, and each partner's vision
   score (revealed only now) – plus the life story.

## Older answers to the original doc's open questions

(Superseded where review 1 says otherwise: time is now 4+4+8, saying no /
skipping / unused time no longer cost stability, scoring is three results.)

1. **Turn order**: event at the start, free simultaneous play, event at the
   end. No fixed turn order – each phone acts whenever it likes; the server
   resolves actions one at a time.
2. **Time**: personal cards cost your personal pool, shared cards the shared
   pool. No borrowing between pools. Cards you can't afford are shown greyed
   with the reason.
3. **Income**: yearly salary × years in the period, paid at the start of the
   period. A new job pays from the next period.
4. **Energy**: 0–10, start 7. +2 per period, jobs drain 0–3 per period,
   hobbies/pets/shared hobbies refill, kids drain 1–2. Changing jobs and
   learning cost energy; travel restores it. 0 energy at the end of a
   period = burnout, -1 stability.
5. **Stability**: + from cards (wedding, baby, home...), per period from
   home (1–3), kids at home (+1 each), some shared hobbies, closeness 7+
   (+1). − for closeness 2 or less, burnout, debt.
6. **Closeness**: 0–10, start 5. Trips, shared hobbies and family cards
   raise it; everyday life lowers it by 2 per period.
7. **Overlapping consequences**: a baby gives both parents 1 less personal
   time next period (parental leave), costs money per year and energy per
   period while the child lives at home (until 20).
8. **Active decisions**: job, personal hobby, home, shared hobby and pet
   stay active until replaced. Replaced ones move to memories/keepsakes.
   Homes are sold for 75% of their price when you move.

## Testing tips

- Two browser tabs: add `&p=2` to the second tab's link.
- Debug (PC only): `-- --view=state.json --shot=out.png` renders a saved
  view and saves a screenshot; `--join=ABCD` joins a room without a link.
