// Life Together: a co-op game for two. A couple lives from 27 to 65 in eight
// life periods. Each period both partners spend personal time on their own
// life (career, learning, hobbies, travel) and share four units of time on
// decisions they must agree on (home, family, trips, shared hobbies). Two
// unexpected events hit every period. Goal: as much shared stability as
// possible at 65 (final score = stability + closeness).
//
// Rules doc: "Pravila drustvene igre - radna verzija". Its open questions are
// answered here; see RULES in games/life-together/README.md.

import { type Ctx, type GameRules, RuleError } from "../rules";

// --- Cards --------------------------------------------------------------------

type Deck = "career" | "learning" | "hobby" | "travel" | "home" | "family" | "trip" | "together";
const PERSONAL: Deck[] = ["career", "learning", "hobby", "travel"];
const SHARED: Deck[] = ["home", "family", "trip", "together"];

interface Card {
  id: string;
  deck: Deck;
  name: string;
  time: number; // time units (personal pool or shared pool)
  money?: number; // from the shared purse
  energy?: number; // personal: from that player; shared: from each partner
  from: number; // first period it can be offered (1..8)
  to: number; // last period
  // jobs
  salary?: number; // per year
  stress?: number; // energy lost per period (negative = gained)
  req?: number; // career level needed
  // effects when taken
  level?: number; // + career level
  maxLevel?: number; // ...but never above this
  gain?: number; // + energy now (shared: both)
  closeness?: number;
  stability?: number;
  // effects every period while active (hobbies, homes)
  perEnergy?: number;
  perCloseness?: number;
  perStability?: number;
  // special
  child?: boolean;
  pet?: boolean;
  marry?: boolean;
  once?: boolean;
  needs?: "home" | "kid" | "grownKid" | "married";
  note?: string;
}

function c(deck: Deck, id: string, name: string, time: number, from: number, to: number, rest: Partial<Card> = {}): Card {
  return { id, deck, name, time, from, to, ...rest };
}

const CARDS: Card[] = [
  // Career: a job stays until replaced. Switching costs energy.
  c("career", "intern", "Intern", 2, 1, 2, { salary: 2, stress: 1, req: 0, energy: 1 }),
  c("career", "barista", "Barista", 2, 1, 4, { salary: 2, stress: 0, req: 0, energy: 1 }),
  c("career", "shop", "Shop assistant", 2, 1, 6, { salary: 3, stress: 1, req: 0, energy: 1 }),
  c("career", "driver", "Delivery driver", 2, 1, 6, { salary: 3, stress: 1, req: 0, energy: 1 }),
  c("career", "clerk", "Office clerk", 2, 1, 8, { salary: 4, stress: 1, req: 0, energy: 2 }),
  c("career", "sales", "Sales rep", 2, 1, 7, { salary: 5, stress: 2, req: 0, energy: 2 }),
  c("career", "junior_dev", "Junior developer", 2, 1, 4, { salary: 5, stress: 1, req: 1, energy: 2 }),
  c("career", "teacher", "Teacher", 2, 1, 8, { salary: 4, stress: 1, req: 1, energy: 2 }),
  c("career", "nurse", "Nurse", 2, 1, 8, { salary: 5, stress: 2, req: 1, energy: 2 }),
  c("career", "designer", "Graphic designer", 2, 1, 7, { salary: 5, stress: 1, req: 1, energy: 2 }),
  c("career", "chef", "Chef", 2, 1, 7, { salary: 5, stress: 2, req: 1, energy: 2 }),
  c("career", "freelancer", "Freelancer", 2, 2, 8, { salary: 5, stress: 0, req: 1, energy: 2 }),
  c("career", "engineer", "Engineer", 2, 2, 8, { salary: 7, stress: 2, req: 2, energy: 2 }),
  c("career", "manager", "Team manager", 2, 2, 8, { salary: 7, stress: 2, req: 2, energy: 2 }),
  c("career", "business", "Own business", 3, 2, 7, { salary: 9, stress: 3, req: 2, energy: 3 }),
  c("career", "doctor", "Doctor", 3, 3, 8, { salary: 9, stress: 3, req: 3, energy: 3 }),
  c("career", "lawyer", "Lawyer", 3, 3, 8, { salary: 9, stress: 3, req: 3, energy: 3 }),
  c("career", "director", "Director", 3, 4, 8, { salary: 11, stress: 3, req: 3, energy: 3 }),
  c("career", "consultant", "Consultant", 2, 5, 8, { salary: 8, stress: 1, req: 3, energy: 2 }),
  c("career", "parttime", "Part-time job", 1, 6, 8, { salary: 2, stress: -1, req: 0, energy: 0 }),

  // Learning: raises career level (better jobs).
  c("learning", "online", "Online course", 1, 1, 8, { money: 1, energy: 1, level: 1, maxLevel: 1 }),
  c("learning", "workshop", "Weekend workshop", 1, 1, 8, { money: 2, level: 1, maxLevel: 1 }),
  c("learning", "evening", "Evening classes", 2, 1, 7, { money: 3, energy: 2, level: 1 }),
  c("learning", "masters", "Master's degree", 4, 1, 4, { money: 8, energy: 3, level: 2 }),
  c("learning", "certificate", "Professional certificate", 2, 2, 8, { money: 4, energy: 1, level: 1 }),
  c("learning", "language", "Learn a language", 2, 1, 8, { money: 2, energy: 1, level: 1, maxLevel: 2 }),
  c("learning", "mentor", "Find a mentor", 1, 2, 8, { energy: 1, level: 1, maxLevel: 2 }),
  c("learning", "conference", "Conference abroad", 2, 1, 8, { money: 2, gain: 1, level: 1, maxLevel: 3 }),

  // Personal hobby: one at a time, gives energy every period.
  c("hobby", "running", "Running", 1, 1, 7, { money: 1, gain: 1, perEnergy: 1 }),
  c("hobby", "guitar", "Guitar lessons", 2, 1, 8, { money: 3, gain: 1, perEnergy: 1, closeness: 1, note: "Serenades included" }),
  c("hobby", "gym", "Gym", 1, 1, 6, { money: 2, gain: 1, perEnergy: 2 }),
  c("hobby", "painting", "Painting", 2, 1, 8, { money: 2, gain: 1, perEnergy: 1 }),
  c("hobby", "chess", "Chess club", 1, 1, 8, { money: 1, gain: 1, perEnergy: 1 }),
  c("hobby", "photo", "Photography", 2, 1, 8, { money: 4, gain: 1, perEnergy: 2 }),
  c("hobby", "yoga", "Yoga", 1, 2, 8, { money: 2, gain: 1, perEnergy: 2 }),
  c("hobby", "fishing", "Fishing", 1, 3, 8, { money: 2, gain: 1, perEnergy: 2 }),
  c("hobby", "bonsai", "Bonsai", 1, 4, 8, { money: 1, gain: 1, perEnergy: 1 }),
  c("hobby", "choir", "Choir", 1, 1, 8, { money: 1, gain: 1, perEnergy: 1, stability: 1 }),
  c("hobby", "football", "Five-a-side football", 1, 1, 5, { money: 1, gain: 1, perEnergy: 2 }),
  c("hobby", "novel", "Write a novel", 3, 2, 8, { gain: 1, perEnergy: 1, stability: 1 }),

  // Personal travel: one-off, becomes a memory.
  c("travel", "hike", "Solo hiking trip", 2, 1, 7, { money: 2, gain: 3 }),
  c("travel", "friends", "City break with friends", 2, 1, 8, { money: 4, gain: 3, closeness: -1 }),
  c("travel", "backpack", "Backpacking month", 3, 1, 3, { money: 6, gain: 4, closeness: -1 }),
  c("travel", "spa", "Spa weekend", 1, 2, 8, { money: 3, gain: 2 }),
  c("travel", "festival", "Music festival", 1, 1, 4, { money: 3, gain: 2 }),
  c("travel", "retreat", "Silent retreat", 2, 3, 8, { money: 3, gain: 4 }),
  c("travel", "oldfriend", "Visit an old friend", 1, 1, 8, { money: 1, gain: 2 }),
  c("travel", "camino", "Walk the Camino", 4, 4, 8, { money: 5, gain: 5, stability: 1 }),

  // Home: one at a time; the old one is sold for 75%.
  c("home", "flat", "Cozy flat", 2, 1, 8, { money: 24, stability: 1, perStability: 1 }),
  c("home", "apartment", "City apartment", 3, 2, 8, { money: 40, stability: 2, perStability: 2 }),
  c("home", "cottage", "Countryside cottage", 3, 3, 8, { money: 45, stability: 1, closeness: 1, perStability: 2 }),
  c("home", "house", "Family house", 3, 2, 8, { money: 55, stability: 2, closeness: 1, perStability: 2 }),
  c("home", "villa", "Villa with a garden", 4, 4, 8, { money: 90, stability: 3, closeness: 1, perStability: 3 }),
  c("home", "renovate", "Renovate the home", 2, 2, 8, { money: 10, stability: 1, closeness: 1, needs: "home" }),

  // Family
  c("family", "wedding", "Big wedding", 3, 1, 4, { money: 10, stability: 3, closeness: 2, marry: true }),
  c("family", "smallwedding", "Small wedding", 2, 1, 6, { money: 3, stability: 2, closeness: 2, marry: true }),
  c("family", "baby", "Have a baby", 3, 1, 4, { money: 4, energy: 1, stability: 2, closeness: 1, child: true }),
  c("family", "dog", "Adopt a dog", 1, 1, 7, { money: 2, stability: 1, closeness: 1, pet: true, perEnergy: 1 }),
  c("family", "cat", "Adopt a cat", 1, 1, 8, { money: 1, closeness: 1, stability: 1, pet: true }),
  c("family", "sundays", "Sunday family lunches", 1, 1, 8, { stability: 1 }),
  c("family", "godparents", "Become godparents", 1, 2, 6, { money: 2, stability: 1, closeness: 1, once: true }),
  c("family", "party", "Big birthday party", 1, 1, 8, { money: 3, stability: 1, closeness: 1 }),
  c("family", "school", "School plays & homework", 2, 2, 8, { money: 1, stability: 1, closeness: 1, needs: "kid" }),
  c("family", "vows", "Renew your vows", 2, 5, 8, { money: 4, stability: 1, closeness: 2, needs: "married", once: true }),
  c("family", "grandkids", "Babysit the grandkids", 2, 6, 8, { stability: 2, closeness: 1, needs: "grownKid" }),

  // Trips together: become keepsakes at the end of the period.
  c("trip", "lake", "Weekend at the lake", 1, 1, 8, { money: 2, gain: 1, closeness: 1 }),
  c("trip", "camping", "Camping trip", 1, 1, 5, { money: 1, closeness: 1 }),
  c("trip", "mountains", "Mountain cabin", 1, 1, 8, { money: 3, gain: 2, closeness: 1 }),
  c("trip", "seaside", "Summer by the sea", 2, 1, 8, { money: 5, gain: 2, closeness: 2 }),
  c("trip", "roadtrip", "Road trip", 2, 1, 6, { money: 4, gain: 1, closeness: 2 }),
  c("trip", "paris", "Paris getaway", 2, 1, 8, { money: 8, closeness: 3 }),
  c("trip", "honeymoon", "Honeymoon", 2, 1, 6, { money: 8, gain: 1, closeness: 3, stability: 1, needs: "married", once: true }),
  c("trip", "familyholiday", "Holiday with the kids", 2, 2, 7, { money: 6, closeness: 2, stability: 1, needs: "kid" }),
  c("trip", "safari", "Safari", 3, 3, 8, { money: 20, gain: 2, closeness: 3, stability: 1 }),
  c("trip", "cruise", "Mediterranean cruise", 3, 5, 8, { money: 15, gain: 2, closeness: 3 }),
  c("trip", "world", "Around the world", 4, 3, 8, { money: 30, gain: 3, closeness: 4, stability: 2, once: true }),

  // Shared hobby: one at a time, keeps giving every period.
  c("together", "dance", "Dance classes", 2, 1, 8, { money: 3, closeness: 2, perCloseness: 1 }),
  c("together", "cooking", "Cooking together", 1, 1, 8, { money: 1, closeness: 1, perCloseness: 1 }),
  c("together", "hikingclub", "Hiking club", 2, 1, 7, { money: 2, closeness: 1, perCloseness: 1, perEnergy: 1 }),
  c("together", "boardgames", "Board game nights", 1, 1, 8, { money: 1, closeness: 1, perStability: 1 }),
  c("together", "volunteer", "Volunteering", 2, 1, 8, { closeness: 1, perStability: 1 }),
  c("together", "garden", "Gardening together", 2, 2, 8, { money: 2, closeness: 1, perCloseness: 1, perEnergy: 1, needs: "home" }),
  c("together", "tennis", "Tennis doubles", 2, 1, 6, { money: 3, closeness: 1, perCloseness: 1, perEnergy: 1 }),
  c("together", "bookclub", "Book club for two", 1, 1, 8, { money: 1, perCloseness: 1 }),
  c("together", "italian", "Learn Italian together", 2, 1, 8, { money: 2, closeness: 2, perCloseness: 1 }),
  c("together", "oldcar", "Restore an old car", 3, 3, 8, { money: 6, closeness: 1, perCloseness: 1, perStability: 1 }),
];

const CARD: Record<string, Card> = Object.fromEntries(CARDS.map((k) => [k.id, k]));

// --- Periods ------------------------------------------------------------------

const PERIODS: [number, number][] = [
  [27, 30], [30, 35], [35, 40], [40, 45], [45, 50], [50, 55], [55, 60], [60, 65],
];
const ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"];
const years = (p: number) => PERIODS[p - 1][1] - PERIODS[p - 1][0];

const TIME = 4; // per pool per period
const MAX_ENERGY = 10;
const MAX_CLOSENESS = 10;
const RENT = 2; // per year without an own home
const LIVING = 2; // per year, everyday costs for the household
const KID_COST = 2; // per year per child at home
const REST = 2; // energy back each period
const KID_YEARS = 4; // periods a child lives at home
const MAX_KIDS = 3;

// --- State --------------------------------------------------------------------

interface Note {
  p: number; // period
  t: string;
  tone?: "good" | "bad";
}

interface PlayerState {
  energy: number;
  level: number;
  time: number;
  job: string | null;
  hobby: string | null;
  memories: Note[];
  offer: { deck: Deck; cards: string[] } | null;
  drawn: Deck[];
  ready: boolean;
  jobChoices: string[];
  leave: number; // time units lost next period (new baby)
}

interface SharedOffer {
  deck: Deck;
  by: string;
  cards: string[];
  proposed: string | null;
  proposedBy: string | null;
}

interface State {
  phase: "lobby" | "jobs" | "play" | "over";
  period: number;
  money: number;
  stability: number;
  closeness: number;
  sharedTime: number;
  home: string | null;
  kids: number[]; // birth periods
  pet: string | null;
  together: string | null;
  married: boolean;
  done: string[]; // once-only cards already used
  trips: string[]; // this period, become keepsakes at the end
  keepsakes: Note[];
  sharedDrawn: Deck[];
  sharedOffer: SharedOffer | null;
  sharedActivity: boolean;
  event: { name: string; text: string; tone: "good" | "bad" | "" } | null;
  report: { seq: number; title: string; lines: Note[] } | null;
  log: Note[];
  eventDeck: string[];
  players: Record<string, PlayerState>;
  final: { score: number; title: string; text: string } | null;
}

function newPlayer(): PlayerState {
  return { energy: 7, level: 0, time: TIME, job: null, hobby: null, memories: [], offer: null, drawn: [], ready: false, jobChoices: [], leave: 0 };
}

function fresh(): State {
  return {
    phase: "lobby", period: 1, money: 5, stability: 0, closeness: 5, sharedTime: TIME,
    home: null, kids: [], pet: null, together: null, married: false, done: [], trips: [], keepsakes: [],
    sharedDrawn: [], sharedOffer: null, sharedActivity: false, event: null, report: null, log: [],
    eventDeck: [], players: {}, final: null,
  };
}

const clamp = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));

// --- Events -------------------------------------------------------------------

interface Ev {
  id: string;
  name: string;
  from?: number;
  to?: number;
  tone: "good" | "bad" | "";
  when?: (s: State, ids: string[]) => boolean;
  /** Mutates s. Returns the text shown. `who` is a random player (or one fitting `pick`). */
  apply: (s: State, who: string, name: (id: string) => string, ids: string[]) => string;
  pick?: (s: State, id: string) => boolean;
}

const activeKids = (s: State) => s.kids.filter((b) => s.period - b < KID_YEARS).length;
const grownKids = (s: State) => s.kids.filter((b) => s.period - b >= KID_YEARS).length;
const energy = (s: State, id: string, d: number) => (s.players[id].energy = clamp(s.players[id].energy + d, 0, MAX_ENERGY));
const close = (s: State, d: number) => (s.closeness = clamp(s.closeness + d, 0, MAX_CLOSENESS));

const EVENTS: Ev[] = [
  { id: "promotion", name: "Promotion!", tone: "good", pick: (s, id) => !!s.players[id].job,
    apply: (s, who, n) => { s.players[who].level = Math.min(3, s.players[who].level + 1); s.money += 4; return `${n(who)} gets promoted: +4 money and +1 career level.`; } },
  { id: "layoffs", name: "Layoffs", tone: "bad", from: 2, pick: (s, id) => !!s.players[id].job,
    apply: (s, who, n) => { const j = s.players[who].job!; s.players[who].memories.push({ p: s.period, t: `Worked as ${CARD[j].name.toLowerCase()}` }); s.players[who].job = null; energy(s, who, -1); return `${n(who)} loses the job as ${CARD[j].name.toLowerCase()}. No salary until a new job is found.`; } },
  { id: "inheritance", name: "Inheritance", tone: "good", from: 3,
    apply: (s) => { s.money += 12; return "A distant aunt leaves you 12 money."; } },
  { id: "car", name: "The car breaks down", tone: "bad",
    apply: (s) => { s.money -= 4; return "Repairs cost 4 money."; } },
  { id: "flu", name: "Flu season", tone: "bad",
    apply: (s, _w, _n, ids) => { ids.forEach((id) => energy(s, id, -2)); return "You both catch the flu: -2 energy each."; } },
  { id: "pipe", name: "Burst pipe", tone: "bad",
    apply: (s) => { const cost = s.home ? 5 : 1; s.money -= cost; return s.home ? "Water everywhere. Fixing it costs 5 money." : "The landlord pays most of it. You lose 1 money."; } },
  { id: "bonus", name: "Bonus at work", tone: "good", pick: (s, id) => !!s.players[id].job,
    apply: (s, who, n) => { s.money += 5; return `${n(who)} gets a bonus: +5 money.`; } },
  { id: "friends", name: "Old friends visit", tone: "good",
    apply: (s) => { close(s, 1); s.money -= 1; return "A long night of stories: +1 closeness, -1 money."; } },
  { id: "argument", name: "A big argument", tone: "bad",
    apply: (s) => { close(s, -2); return "Words were said: -2 closeness."; } },
  { id: "lottery", name: "Scratch card win", tone: "good",
    apply: (s) => { s.money += 3; return "+3 money. Lucky!"; } },
  { id: "back", name: "Back pain", tone: "bad", from: 3,
    apply: (s, who, n) => { energy(s, who, -3); return `${n(who)} hurts their back: -3 energy.`; } },
  { id: "tax", name: "Tax refund", tone: "good",
    apply: (s) => { s.money += 3; return "+3 money back from the state."; } },
  { id: "parents", name: "Parents need help", tone: "bad", from: 3,
    apply: (s, _w, _n, ids) => { s.money -= 3; ids.forEach((id) => energy(s, id, -1)); s.stability += 1; return "You help out: -3 money, -1 energy each, but +1 stability."; } },
  { id: "kidsick", name: "Sick kid", tone: "bad", when: (s) => activeKids(s) > 0,
    apply: (s, _w, _n, ids) => { s.money -= 2; ids.forEach((id) => energy(s, id, -1)); return "Sleepless nights: -2 money, -1 energy each."; } },
  { id: "kidstar", name: "Proud parents", tone: "good", when: (s) => activeKids(s) > 0,
    apply: (s) => { s.stability += 1; close(s, 1); return "Your kid wins a school prize: +1 stability, +1 closeness."; } },
  { id: "surprise", name: "Surprise!", tone: "good", from: 2, to: 4, when: (s) => s.kids.length < MAX_KIDS,
    apply: (s, _w, _n, ids) => { s.kids.push(s.period); s.keepsakes.push({ p: s.period, t: "Surprise baby" }); s.stability += 1; ids.forEach((id) => (s.players[id].leave = 1)); return "An unplanned baby is on the way! +1 stability. Next period you each have 1 less personal time."; } },
  { id: "crash", name: "Market crash", tone: "bad", from: 2, when: (s) => s.money > 10,
    apply: (s) => { const loss = Math.ceil(s.money * 0.2); s.money -= loss; return `Savings shrink by ${loss} money.`; } },
  { id: "boom", name: "Market boom", tone: "good", from: 2, when: (s) => s.money > 10,
    apply: (s) => { const gain = Math.ceil(s.money * 0.15); s.money += gain; return `Savings grow by ${gain} money.`; } },
  { id: "quiet", name: "Quiet years", tone: "",
    apply: () => "Nothing special happens. Sometimes that's nice." },
  { id: "anniversary", name: "Anniversary", tone: "good",
    apply: (s) => { close(s, 1); return "A candle-lit dinner: +1 closeness."; } },
  { id: "health", name: "Health scare", tone: "bad", from: 5,
    apply: (s, who, n) => { energy(s, who, -3); s.money -= 2; close(s, 1); return `${n(who)} spends a week in hospital: -3 energy, -2 money. It brings you closer: +1 closeness.`; } },
  { id: "petsick", name: "Vet bills", tone: "bad", when: (s) => !!s.pet,
    apply: (s) => { s.money -= 3; return "The pet eats a sock: -3 money."; } },
  { id: "neighbours", name: "Noisy neighbours", tone: "bad",
    apply: (s, _w, _n, ids) => { ids.forEach((id) => energy(s, id, -1)); return "Nobody sleeps well: -1 energy each."; } },
  { id: "dividend", name: "Side income", tone: "good", from: 3,
    apply: (s) => { s.money += 4; return "An old investment pays off: +4 money."; } },
  { id: "emptynest", name: "Empty nest", tone: "good", from: 5, when: (s) => grownKids(s) > 0,
    apply: (s, _w, _n, ids) => { ids.forEach((id) => energy(s, id, 2)); close(s, 1); return "The kids have moved out. Quiet house: +2 energy each, +1 closeness."; } },
  { id: "jealous", name: "Too busy", tone: "bad", when: (s, ids) => ids.some((id) => (CARD[s.players[id].job ?? ""]?.stress ?? 0) >= 3),
    apply: (s) => { close(s, -1); s.stability -= 1; return "Work eats every evening: -1 closeness, -1 stability."; } },
];
const EVENT: Record<string, Ev> = Object.fromEntries(EVENTS.map((e) => [e.id, e]));

// --- Helpers ------------------------------------------------------------------

function ids(ctx: Ctx): string[] {
  return ctx.players.slice(0, 2).map((p) => p.id);
}

function nameFn(ctx: Ctx) {
  return (id: string) => ctx.players.find((p) => p.id === id)?.name ?? "?";
}

function log(s: State, t: string, tone?: "good" | "bad") {
  s.log.push({ p: s.period, t, tone });
  if (s.log.length > 60) s.log = s.log.slice(-60);
}

/** Can this card be offered at all right now (period, once, needs)? */
function eligible(s: State, k: Card, pid: string): boolean {
  if (s.period < k.from || s.period > k.to) return false;
  if (k.once && s.done.includes(k.id)) return false;
  const p = s.players[pid];
  if (k.deck === "career" && p.job === k.id) return false;
  if (k.deck === "hobby" && p.hobby === k.id) return false;
  if (k.deck === "learning" && p.level >= (k.maxLevel ?? 3)) return false;
  if (k.deck === "home" && s.home === k.id) return false;
  if (k.deck === "together" && s.together === k.id) return false;
  if (k.marry && s.married) return false;
  if (k.child && s.kids.length >= MAX_KIDS) return false;
  if (k.pet && s.pet) return false;
  if (k.needs === "home" && !s.home) return false;
  if (k.needs === "kid" && activeKids(s) === 0) return false;
  if (k.needs === "grownKid" && grownKids(s) === 0) return false;
  if (k.needs === "married" && !s.married) return false;
  return true;
}

function homeResale(s: State): number {
  return s.home && CARD[s.home].deck === "home" ? Math.floor((CARD[s.home].money ?? 0) * 0.75) : 0;
}

function price(s: State, k: Card): number {
  const m = k.money ?? 0;
  if (k.deck === "home" && k.id !== "renovate") return Math.max(0, m - homeResale(s));
  return m;
}

/** Why this card can't be taken now ("" = it can). pid = who would take it (personal cards). */
function blocker(s: State, k: Card, pid: string, all: string[]): string {
  const shared = SHARED.includes(k.deck);
  const time = shared ? s.sharedTime : s.players[pid].time;
  if (k.time > time) return shared ? "Not enough shared time" : "Not enough time";
  if (price(s, k) > s.money) return "Not enough money";
  const e = k.energy ?? 0;
  if (shared) {
    if (all.some((id) => s.players[id].energy < e)) return "Not enough energy";
  } else if (s.players[pid].energy < e) return "Not enough energy";
  if (k.req !== undefined && s.players[pid].level < k.req) return `Needs career level ${k.req}`;
  return "";
}

function draw(s: State, deck: Deck, pid: string, ctx: Ctx): string[] {
  const pool = CARDS.filter((k) => k.deck === deck && eligible(s, k, pid));
  return ctx.shuffle(pool).slice(0, 3).map((k) => k.id);
}

function nextEvent(s: State, ctx: Ctx, all: string[]): Ev {
  for (let tries = 0; tries < 2; tries++) {
    if (s.eventDeck.length === 0) s.eventDeck = ctx.shuffle(EVENTS.map((e) => e.id));
    const idx = s.eventDeck.findIndex((id) => {
      const e = EVENT[id];
      if (e.from && s.period < e.from) return false;
      if (e.to && s.period > e.to) return false;
      if (e.when && !e.when(s, all)) return false;
      if (e.pick && !all.some((pid) => e.pick!(s, pid))) return false;
      return true;
    });
    if (idx >= 0) return EVENT[s.eventDeck.splice(idx, 1)[0]];
    s.eventDeck = [];
  }
  return EVENT.quiet;
}

function runEvent(s: State, ctx: Ctx, all: string[]): { name: string; text: string; tone: Ev["tone"] } {
  const e = nextEvent(s, ctx, all);
  const candidates = e.pick ? all.filter((id) => e.pick!(s, id)) : all;
  const who = candidates[Math.floor(ctx.random() * candidates.length)];
  const text = e.apply(s, who, nameFn(ctx), all);
  return { name: e.name, text, tone: e.tone };
}

// --- Period flow --------------------------------------------------------------

function startPeriod(s: State, ctx: Ctx, lines: Note[]) {
  const all = ids(ctx);
  const n = nameFn(ctx);
  const y = years(s.period);
  s.sharedTime = TIME;
  s.sharedDrawn = [];
  s.sharedOffer = null;
  s.sharedActivity = false;
  s.trips = [];

  // Income and costs
  let income = 0;
  for (const id of all) income += (CARD[s.players[id].job ?? ""]?.salary ?? 0) * y;
  const living = LIVING * y;
  const rent = s.home ? 0 : RENT * y;
  const kids = activeKids(s) * KID_COST * y;
  s.money += income - living - rent - kids;
  const costs = [`living ${living}`, rent ? `rent ${rent}` : "", kids ? `kids ${kids}` : ""].filter(Boolean).join(", ");
  lines.push({ p: s.period, t: `Salaries for ${y} years: +${income} money. Costs: ${costs}.` });

  // Energy and time
  for (const id of all) {
    const p = s.players[id];
    p.time = TIME - p.leave;
    if (p.leave) lines.push({ p: s.period, t: `${n(id)} is on parental leave: ${p.time} personal time.` });
    p.leave = 0;
    p.drawn = [];
    p.offer = null;
    p.ready = false;
    let d = REST;
    d -= CARD[p.job ?? ""]?.stress ?? 0;
    d += CARD[p.hobby ?? ""]?.perEnergy ?? 0;
    d += CARD[s.together ?? ""]?.perEnergy ?? 0;
    d += CARD[s.pet ?? ""]?.perEnergy ?? 0;
    if (activeKids(s) > 0) d -= Math.min(2, activeKids(s));
    energy(s, id, d);
  }
  const tc = CARD[s.together ?? ""]?.perCloseness ?? 0;
  if (tc) {
    close(s, tc);
    lines.push({ p: s.period, t: `${CARD[s.together!].name}: +${tc} closeness.`, tone: "good" });
  }

  const ev = runEvent(s, ctx, all);
  s.event = ev;
  log(s, `${ev.name}: ${ev.text}`, ev.tone || undefined);
}

function endPeriod(s: State, ctx: Ctx) {
  const all = ids(ctx);
  const n = nameFn(ctx);
  const lines: Note[] = [];
  const p = s.period;
  const add = (t: string, tone?: "good" | "bad") => {
    lines.push({ p, t, tone });
    log(s, t, tone);
  };

  const ev = runEvent(s, ctx, all);
  add(`${ev.name}: ${ev.text}`, ev.tone || undefined);

  if (s.sharedTime >= 2) {
    s.stability -= 1;
    add(`${s.sharedTime} shared time left unused: -1 stability.`, "bad");
  }
  close(s, -1);
  add("Everyday life wears on you: -1 closeness.", "bad");
  if (!s.sharedActivity) {
    close(s, -1);
    add("Nothing done together this period: another -1 closeness.", "bad");
  }
  if (s.closeness >= 7) {
    s.stability += 1;
    add("You're close (7+ closeness): +1 stability.", "good");
  } else if (s.closeness <= 2) {
    s.stability -= 1;
    add("You're drifting apart (2 or less closeness): -1 stability.", "bad");
  }
  const hs = CARD[s.home ?? ""]?.perStability ?? 0;
  if (hs) {
    s.stability += hs;
    add(`Your ${CARD[s.home!].name.toLowerCase()}: +${hs} stability.`, "good");
  }
  const ts = CARD[s.together ?? ""]?.perStability ?? 0;
  if (ts) {
    s.stability += ts;
    add(`${CARD[s.together!].name}: +${ts} stability.`, "good");
  }
  const kids = activeKids(s);
  if (kids) {
    s.stability += kids;
    add(`Raising ${kids === 1 ? "a child" : `${kids} children`}: +${kids} stability.`, "good");
  }
  for (const id of all) {
    if (s.players[id].energy === 0) {
      s.stability -= 1;
      add(`${n(id)} is burnt out (0 energy): -1 stability.`, "bad");
    }
  }
  if (s.money < 0) {
    s.stability -= 2;
    add("You're in debt: -2 stability.", "bad");
  }
  for (const t of s.trips) s.keepsakes.push({ p, t: CARD[t].name });
  s.trips = [];
  // Kids who leave home this period
  for (const b of s.kids) if (p + 1 - b === KID_YEARS) add("A child grows up and moves out.", "good");

  if (p >= PERIODS.length) {
    s.phase = "over";
    for (const id of all) {
      const pl = s.players[id];
      if (pl.job) pl.memories.push({ p, t: `Retired as ${CARD[pl.job].name.toLowerCase()}` });
      if (pl.hobby) pl.memories.push({ p, t: CARD[pl.hobby].name });
      pl.offer = null;
    }
    if (s.home) s.keepsakes.push({ p, t: `Retired in your ${CARD[s.home].name.toLowerCase()}` });
    const score = s.stability + s.closeness;
    const [title, text] =
      score >= 45 ? ["A legendary life", "Decades of teamwork. People ask you for advice."]
      : score >= 35 ? ["A beautiful life", "Solid, warm and full of stories."]
      : score >= 25 ? ["A good life", "Ups and downs, but you made it together."]
      : score >= 15 ? ["A bumpy road", "You made it to 65 - with a few scars."]
      : ["Two separate lives", "Somewhere along the way you stopped being a team."];
    s.final = { score, title, text };
    s.report = { seq: (s.report?.seq ?? 0) + 1, title: `Period ${ROMAN[p - 1]} is over - you're 65!`, lines };
    log(s, `Retired at 65. Final score: ${score}.`);
    return;
  }

  s.period = p + 1;
  startPeriod(s, ctx, lines);
  s.report = { seq: (s.report?.seq ?? 0) + 1, title: `Period ${ROMAN[p - 1]} is over`, lines };
  lines.push({ p: s.period, t: `${s.event!.name}: ${s.event!.text}`, tone: s.event!.tone || undefined });
}

// --- Taking cards -------------------------------------------------------------

function applyCard(s: State, k: Card, pid: string, ctx: Ctx, all: string[]) {
  const n = nameFn(ctx);
  const p = s.players[pid];
  const shared = SHARED.includes(k.deck);
  if (shared) s.sharedTime -= k.time;
  else p.time -= k.time;
  s.money -= price(s, k);
  if (k.deck === "home" && k.id !== "renovate" && s.home) {
    s.keepsakes.push({ p: s.period, t: `Lived in a ${CARD[s.home].name.toLowerCase()}` });
  }
  const e = k.energy ?? 0;
  if (shared) all.forEach((id) => energy(s, id, -e + (k.gain ?? 0)));
  else energy(s, pid, -e + (k.gain ?? 0));
  if (k.closeness) close(s, k.closeness);
  if (k.stability) s.stability += k.stability;
  if (k.level) p.level = Math.min(k.maxLevel ?? 3, p.level + k.level);
  if (k.once) s.done.push(k.id);
  if (shared) s.sharedActivity = true;

  const who = n(pid);
  switch (k.deck) {
    case "career":
      if (p.job) p.memories.push({ p: s.period, t: `Worked as ${CARD[p.job].name.toLowerCase()}` });
      p.job = k.id;
      log(s, `${who} starts a new job: ${k.name} (${k.salary}/year).`);
      break;
    case "learning":
      p.memories.push({ p: s.period, t: k.name });
      log(s, `${who}: ${k.name}. Career level ${p.level}.`);
      break;
    case "hobby":
      if (p.hobby) p.memories.push({ p: s.period, t: CARD[p.hobby].name });
      p.hobby = k.id;
      log(s, `${who} picks up a new hobby: ${k.name}.`);
      break;
    case "travel":
      p.memories.push({ p: s.period, t: k.name });
      log(s, `${who}: ${k.name}.`);
      break;
    case "home":
      if (k.id !== "renovate") s.home = k.id;
      log(s, k.id === "renovate" ? "You renovate the home." : `You move into a ${k.name.toLowerCase()}.`, "good");
      break;
    case "family":
      if (k.marry) s.married = true;
      if (k.child) {
        s.kids.push(s.period);
        all.forEach((id) => (s.players[id].leave = 1));
      }
      if (k.pet) s.pet = k.id;
      if (k.marry || k.child || k.pet || k.once) s.keepsakes.push({ p: s.period, t: k.name });
      log(s, `${k.name}!`, "good");
      break;
    case "trip":
      s.trips.push(k.id);
      log(s, `Together: ${k.name}.`, "good");
      break;
    case "together":
      if (s.together) s.keepsakes.push({ p: s.period, t: CARD[s.together].name });
      s.together = k.id;
      log(s, `New shared hobby: ${k.name}.`, "good");
      break;
  }
}

// --- Rules --------------------------------------------------------------------

function beginGame(s: State, ctx: Ctx) {
  for (const id of ids(ctx)) s.players[id] = newPlayer();
  s.phase = "jobs";
  for (const id of ids(ctx)) {
    const pool = CARDS.filter((k) => k.deck === "career" && k.req === 0 && k.from <= 1);
    s.players[id].jobChoices = ctx.shuffle(pool).slice(0, 3).map((k) => k.id);
  }
}

export const lifeTogether: GameRules<State> = {
  minPlayers: 2,
  maxPlayers: 2,

  setup: () => fresh(),

  join(state) {
    if (state.phase !== "lobby") throw new RuleError("This game has already started");
    return state;
  },

  action(state, playerId, action, ctx) {
    const s: State = JSON.parse(JSON.stringify(state));
    const all = ids(ctx);
    const n = nameFn(ctx);
    const type = action?.type;

    if (type === "start" || type === "restart") {
      if (all.length < 2) throw new RuleError("Waiting for your partner to join");
      if (type === "start" && s.phase !== "lobby") throw new RuleError("Already started");
      if (type === "restart" && s.phase !== "over") throw new RuleError("The game isn't over yet");
      const next = fresh();
      next.eventDeck = [];
      beginGame(next, ctx);
      return next;
    }

    if (s.phase === "lobby") throw new RuleError("The game hasn't started yet");
    if (s.phase === "over") throw new RuleError("The game is over");
    const me = s.players[playerId];
    if (!me) throw new RuleError("You're not in this game");

    switch (type) {
      case "pickJob": {
        if (s.phase !== "jobs") throw new RuleError("Not now");
        if (!me.jobChoices.includes(action.card)) throw new RuleError("Pick one of your offered jobs");
        me.job = action.card;
        me.jobChoices = [];
        log(s, `${n(playerId)} starts out as ${CARD[action.card].name.toLowerCase()}.`);
        if (all.every((id) => s.players[id].job)) {
          s.phase = "play";
          s.period = 1;
          const lines: Note[] = [];
          startPeriod(s, ctx, lines);
          s.report = { seq: 1, title: "Your life together begins", lines: [
            ...lines,
            { p: 1, t: `${s.event!.name}: ${s.event!.text}`, tone: s.event!.tone || undefined },
          ] };
        }
        return s;
      }

      case "draw": {
        if (s.phase !== "play") throw new RuleError("Not now");
        if (me.ready) throw new RuleError("You've ended this period - tap Not yet first");
        const deck = action.deck as Deck;
        if (PERSONAL.includes(deck)) {
          if (me.offer) throw new RuleError("Decide on your open cards first");
          if (me.drawn.includes(deck)) throw new RuleError("You've already drawn from this deck this period");
          if (me.time <= 0) throw new RuleError("No personal time left this period");
          const cards = draw(s, deck, playerId, ctx);
          if (cards.length === 0) throw new RuleError("Nothing on offer here right now");
          me.drawn.push(deck);
          me.offer = { deck, cards };
          return s;
        }
        if (SHARED.includes(deck)) {
          if (s.sharedOffer) throw new RuleError("Decide on the open shared cards first");
          if (s.sharedDrawn.includes(deck)) throw new RuleError("You've already drawn from this deck this period");
          if (s.sharedTime <= 0) throw new RuleError("No shared time left this period");
          const cards = draw(s, deck, playerId, ctx);
          if (cards.length === 0) throw new RuleError("Nothing on offer here right now");
          s.sharedDrawn.push(deck);
          s.sharedOffer = { deck, by: playerId, cards, proposed: null, proposedBy: null };
          return s;
        }
        throw new RuleError("Unknown deck");
      }

      case "take": {
        if (!me.offer) throw new RuleError("No open cards");
        if (!me.offer.cards.includes(action.card)) throw new RuleError("That card isn't on offer");
        const k = CARD[action.card];
        const why = blocker(s, k, playerId, all);
        if (why) throw new RuleError(why);
        me.offer = null;
        applyCard(s, k, playerId, ctx, all);
        return s;
      }

      case "skip": {
        if (!me.offer) throw new RuleError("No open cards");
        me.offer = null;
        return s;
      }

      case "propose": {
        const o = s.sharedOffer;
        if (!o) throw new RuleError("No open shared cards");
        if (o.proposed) throw new RuleError("Something is already proposed");
        if (!o.cards.includes(action.card)) throw new RuleError("That card isn't on offer");
        const why = blocker(s, CARD[action.card], playerId, all);
        if (why) throw new RuleError(why);
        o.proposed = action.card;
        o.proposedBy = playerId;
        for (const id of all) if (id !== playerId) s.players[id].ready = false;
        return s;
      }

      case "answer": {
        const o = s.sharedOffer;
        if (!o || !o.proposed) throw new RuleError("Nothing to answer");
        if (o.proposedBy === playerId) {
          // The proposer takes it back: the cards stay open.
          o.proposed = null;
          o.proposedBy = null;
          return s;
        }
        const k = CARD[o.proposed];
        if (action.yes) {
          const why = blocker(s, k, playerId, all);
          if (why) throw new RuleError(why);
          s.sharedOffer = null;
          applyCard(s, k, o.proposedBy!, ctx, all);
        } else {
          s.sharedOffer = null;
          s.stability -= 1;
          log(s, `${n(playerId)} says no to ${k.name.toLowerCase()}. Not agreeing costs 1 stability.`, "bad");
        }
        return s;
      }

      case "skipShared": {
        const o = s.sharedOffer;
        if (!o) throw new RuleError("No open shared cards");
        if (o.proposed) throw new RuleError("Answer the proposal first");
        s.sharedOffer = null;
        s.stability -= 1;
        log(s, `You give up on the ${o.deck === "together" ? "shared hobby" : o.deck} cards: -1 stability.`, "bad");
        return s;
      }

      case "ready": {
        if (s.phase !== "play") throw new RuleError("Not now");
        if (!action.on) {
          me.ready = false;
          return s;
        }
        if (me.offer) throw new RuleError("Decide on your open cards first");
        if (s.sharedOffer) throw new RuleError("Finish the shared decision first");
        me.ready = true;
        if (all.every((id) => s.players[id].ready)) endPeriod(s, ctx);
        return s;
      }

      default:
        throw new RuleError("Unknown action");
    }
  },

  view(state, playerId, ctx) {
    const s = state;
    const all = ids(ctx);
    const partner = all.find((id) => id !== playerId) ?? "";
    const cardView = (id: string, pid: string, free = false) => {
      const k = CARD[id];
      const why = s.phase === "play" || s.phase === "jobs" ? (s.phase === "jobs" ? "" : blocker(s, k, pid, all)) : "";
      return {
        id: k.id, deck: k.deck, name: k.name, time: free ? 0 : k.time, once: !!k.once,
        money: price(s, k), listMoney: k.money ?? 0, energy: free ? 0 : k.energy ?? 0,
        salary: k.salary ?? null, stress: k.stress ?? null, req: k.req ?? null,
        fx: effects(k), note: k.note ?? (k.deck === "home" && k.id !== "renovate" && s.home ? `Old home sells for ${homeResale(s)}` : ""),
        ok: why === "", why,
      };
    };
    const short = (id: string | null) => (id ? cardView(id, playerId) : null);
    const players: Record<string, unknown> = {};
    for (const id of all) {
      const p = s.players[id];
      if (!p) continue;
      players[id] = {
        energy: p.energy, level: p.level, time: p.time, ready: p.ready, drawn: p.drawn, leave: p.leave,
        job: p.job ? cardView(p.job, id) : null,
        hobby: p.hobby ? cardView(p.hobby, id) : null,
        offer: p.offer ? { deck: p.offer.deck, cards: p.offer.cards.map((c) => cardView(c, id)) } : null,
        memories: p.memories,
        pickedJob: s.phase === "jobs" ? p.jobChoices.length === 0 : true,
      };
    }
    const o = s.sharedOffer;
    const [a, b] = PERIODS[s.period - 1];
    return {
      phase: s.phase,
      period: s.period,
      roman: ROMAN[s.period - 1],
      periods: PERIODS.length,
      ages: [a, b],
      years: years(s.period),
      me: playerId,
      partner,
      money: s.money,
      stability: s.stability,
      closeness: s.closeness,
      sharedTime: s.sharedTime,
      timePerPool: TIME,
      home: short(s.home),
      together: short(s.together),
      pet: short(s.pet),
      kids: activeKids(s),
      grownKids: grownKids(s),
      married: s.married,
      trips: s.trips.map((t) => CARD[t].name),
      keepsakes: s.keepsakes,
      sharedDrawn: s.sharedDrawn,
      sharedOffer: o ? { deck: o.deck, by: o.by, proposed: o.proposed, proposedBy: o.proposedBy,
        cards: o.cards.map((c) => cardView(c, o.proposedBy ?? playerId)) } : null,
      event: s.event,
      report: s.report,
      log: s.log.slice(-30),
      players,
      // Decks with nothing to offer right now (e.g. learning at the top level).
      emptyDecks: s.phase === "play" && s.players[playerId]
        ? [...PERSONAL, ...SHARED].filter((d) => !CARDS.some((k) => k.deck === d && eligible(s, k, playerId)))
        : [],
      jobChoices: s.phase === "jobs" && s.players[playerId] ? s.players[playerId].jobChoices.map((c) => cardView(c, playerId, true)) : [],
      final: s.final,
    };
  },
};

/** Short effect list for display: k = what, v = amount, per = every period. */
function effects(k: Card): { k: string; v: number; per?: boolean }[] {
  const fx: { k: string; v: number; per?: boolean }[] = [];
  if (k.salary !== undefined) fx.push({ k: "salary", v: k.salary });
  if (k.stress) fx.push({ k: "energy", v: -k.stress, per: true });
  if (k.level) fx.push({ k: "level", v: k.level });
  if (k.gain) fx.push({ k: "energy", v: k.gain });
  if (k.closeness) fx.push({ k: "closeness", v: k.closeness });
  if (k.stability) fx.push({ k: "stability", v: k.stability });
  if (k.perEnergy) fx.push({ k: "energy", v: k.perEnergy, per: true });
  if (k.perCloseness) fx.push({ k: "closeness", v: k.perCloseness, per: true });
  if (k.perStability) fx.push({ k: "stability", v: k.perStability, per: true });
  if (k.child) fx.push({ k: "child", v: 1 });
  return fx;
}
