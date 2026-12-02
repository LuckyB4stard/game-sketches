# Review 1 – Claude's decisions on open points and edge cases

How the game implements `review-1-pocetna-pravila.md`, and the choices made where
that doc leaves something open ("za razradu") or doesn't cover a case. All
numbers live in `server/src/games/life-together.ts`. Anything here is easy to
change – it's a first pass, not a final rule.

## Implemented from the doc as written

- Setup per player: starting age 18–45, profession (free text), current position
  (free text), career level, professional ambition (free text).
- One shared starting year; birth year = start year − age.
- Secret life vision: 100% split across the 5 categories (any can be 0%).
  The partner never sees it until the end screen.
- Five-year periods; 4 personal time each + 8 shared time per period.
- Each partner retires at 65 and keeps playing (hobbies, travel, skills and all
  shared decisions). The game ends when both are 65.
- Skill tree, promotions and changing profession (see Career below).
- Three separate results at the end: stability, closeness, and each partner's
  vision score (importance × fulfilment, e.g. 30% × 80% = 24 points).
- Consequences (7.2): saying no to a proposal, skipping shared cards and leaving
  shared time unused cost nothing any more. Money problems hit money and
  stability, never closeness.

## Setup

| Question | Decision |
|---|---|
| Who sets the starting year? | Either player, any time during setup (− / + buttons). Defaults to the current year. |
| Career level at the start | Chosen from Trainee, Junior, Mid-level, Senior, Lead, Top expert, capped by age: one level per 5 years after 18 (18 → Trainee only, 43+ → anything). |
| What does the free-text position do? | It's the shown title until the first career change; after that the title is the level name (e.g. "Senior nurse"). |
| What does the ambition do? | Shown on your card and on the end screen. Not scored (it's free text). |
| Vision steps | 10% steps. You can't hand out more than 100%; you can't start until it's exactly 100%. |
| Starting money | 5 + 1 per 2 years each partner is over 18 (older starters have some savings). |
| Starting skills | Whatever the chosen level needs (e.g. a Senior starts with profession skill 2), so the start is consistent. |
| "Live another life" | Goes back to setup with everything you entered last time kept; you tap ready again. |

## Calendar and periods

| Question | Decision |
|---|---|
| How many periods? | Years until the younger partner turns 65, in 5-year periods. |
| Years that don't divide by 5 | The **last** period takes the rest, so it is 3–7 years (never a 1-year period). Time units per period stay the same. |
| Partner retires mid-period | Salary for the years before 65, pension for the rest of that period. They count as retired from the end of that period (career deck closes then). |
| Pension | Half the salary at retirement (at least 1/yr). Unemployed at 65 → 1/yr. |
| Retired partner's time | Still 4 personal time; career deck closed, skills/hobby/travel open. |
| Which age decides which cards appear? | Personal cards: that player's age. Shared cards and events: the couple's average age. |

## Time and shared decisions

| Question | Decision |
|---|---|
| Shared decks with 8 time | Each shared deck can be opened **twice** per period (personal decks still once). |
| Saying no to a proposal | Costs nothing. The proposed card is removed and the other cards stay open, so either can propose another. |
| Skipping shared cards | Costs nothing. |
| Unused time | Simply lost; no penalty. A soft "are you sure?" if 2+ shared time is left. |
| A free option | Added "Picnic in the park" (trip, 1 shared time, no money) so being broke never blocks doing something together. |

## Career, skill tree, changing profession

- **Levels** (salary per year / energy lost per period): Trainee 2/0, Junior 3/1,
  Mid-level 5/1, Senior 7/2, Lead 9/2, Top expert 11/3.
- **Skill tree**: three branches, three tiers each. The skills deck always offers
  the next tier of every branch (so you pick from the tree, not a random draw).
  - Profession: Core skills → Advanced skills → Mastery (tied to your profession)
  - People: Communication → Team leading → Leadership
  - Business: Budgeting → Networking → Entrepreneurship
  - Cost per tier: 1 time/2 money/1 energy, 2/4/1, 2/6/2.
- **Promotion** ("Go for senior", 2 time, 2 energy) needs: Mid-level → profession 1;
  Senior → profession 2; Lead → profession 2 + people 2; Top expert →
  profession 3 + (people 3 or business 2). The "Promotion!" event only picks
  someone who already has the skills.
- **Other career moves**: go part-time (half pay, much less stress) and back;
  start your own business (needs business 2, 10 money; +3/yr, +1 stress);
  close the business; find a new job after a layoff (same level).
- **Changing profession** (3 time, 5 money, 2 energy): you type the new
  profession; level drops to Junior (Trainee stays Trainee); profession skills
  reset to 0; people and business skills carry over (transferable). Allowed any
  number of times.
- Retired players can still learn skills (counts for personal growth).

## Money, closeness, stability

| Question | Decision |
|---|---|
| Debt | Allowed (events can push you below 0). Each period in debt: 10% interest and −1 stability. You can't buy anything costing money while at 0 or below. |
| Closeness drift | −2 per period ("everyday life"; periods are 5 years now). The old extra −1 for "nothing done together" is gone. |
| Kids | Exact birth year (in the first 3 years of the period they're born in). Children live at home until 20, then move out (shown in the story). Ages show on the board. Max 3; no new babies once either partner is over 44. |
| Parental leave | Unchanged for now: both partners get 1 less personal time the next period. Choosing which parent takes it is still open. |

## End results (formulas)

1. **Stability** – the stability points earned over the whole life. Verdict by
   points per period: 4+ Rock solid, 2.5+ Secure, 1.5+ Steady enough,
   0.5+ Shaky, else Fragile.
2. **Closeness** – average closeness at the end of every period, as a %:
   75+ Inseparable, 55+ Close, 35+ Ups and downs, else Two separate lives.
3. **Vision** – per player, Σ importance × fulfilment. Fulfilment per category (0–100%):
   - Career & success: 12 per best level reached + 12 per level climbed since the
     start + 20 if you ever ran your own business.
   - Family & relationships: married 30, first child 30, second child 10,
     + 3 × average closeness.
   - Home & financial security: own home 40, big home (house/villa) +10, no debt
     at the end 20, savings up to 30 (full at 50 money).
   - Travel & experiences: 12.5 per trip (your solo trips + all trips together).
   - Personal growth & freedom: 10 per skill learned (max 50), 10 per hobby taken
     up (max 30), + 2 × your average energy.

## Not done yet (still open in the doc)

- The **Luxury** resource (7.1).
- Choosing which parent takes parental leave; child development stages and
  schooling beyond "at home until 20".
- Concrete goals inside vision categories (the formulas above stand in for them).
- Profession-specific skill names (the tree is the same for every profession;
  only the profession branch carries the profession's name).
- The event/card catalogue is still the old one, retuned to ages instead of
  fixed periods.

## Old rooms

Rooms saved by the previous version restart in the lobby (the state format changed).
