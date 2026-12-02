// Life Together: a co-op game for two. Each partner starts at their own age
// (18-45) with their own profession, on one shared calendar. Life is played in
// five-year periods: each period both partners spend 4 personal time units on
// their own life (career, skills, hobbies, travel) and share 8 time units on
// decisions they must agree on (home, family, trips, shared hobbies). Two
// unexpected events hit every period. Each partner retires at 65; the game ends
// when both are 65.
//
// At the start each partner secretly splits 100% of importance between five
// life categories (their life vision). At the end there are three results:
// stability of the shared life, closeness, and each partner's own vision.
//
// Rules docs: games/life-together/README.md, review-1-pocetna-pravila.md and
// review-1-decisions.md (how this file fills in that doc's open points).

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
  from: number; // age band it can be offered in: see ageFrom / ageTo
  to: number;
  // career moves (built per player, see dynCard)
  salary?: number; // per year after the move
  stress?: number;
  sub?: string; // subtitle shown on the card
  // effects when taken
  gain?: number; // + energy now (shared: both)
  closeness?: number;
  stability?: number;
  skill?: boolean;
  // effects every period while active (hobbies, homes)
  perEnergy?: number;
  perCloseness?: number;
  perStability?: number;
  // special
  child?: boolean;
  pet?: boolean;
  marry?: boolean;
  once?: boolean;
  big?: boolean; // a big home (counts extra for the home vision)
  needs?: "home" | "kid" | "grownKid" | "married";
  note?: string;
}

function c(deck: Deck, id: string, name: string, time: number, from: number, to: number, rest: Partial<Card> = {}): Card {
  return { id, deck, name, time, from, to, ...rest };
}

// `from`/`to` are life stages 1..8 (1 = under 30, 2 = 30-34, ... 8 = 60+).
// Personal cards check that player's age, shared cards the couple's average age.
const ageFrom = (stage: number) => (stage <= 1 ? 0 : 25 + 5 * (stage - 1));
const ageTo = (stage: number) => (stage >= 8 ? 999 : 29 + 5 * (stage - 1));

const CARDS: Card[] = [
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
  c("home", "house", "Family house", 3, 2, 8, { money: 55, stability: 2, closeness: 1, perStability: 2, big: true }),
  c("home", "villa", "Villa with a garden", 4, 4, 8, { money: 90, stability: 3, closeness: 1, perStability: 3, big: true }),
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
  c("trip", "picnic", "Picnic in the park", 1, 1, 8, { closeness: 1, note: "Free - always an option" }),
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

// --- Career: levels and the skill tree -----------------------------------------

type Work = "full" | "part" | "business" | "none" | "retired";
type Branch = "craft" | "people" | "biz";
const BRANCHES: Branch[] = ["craft", "people", "biz"];

const LEVELS = ["Trainee", "Junior", "Mid-level", "Senior", "Lead", "Top expert"];
const TOP = LEVELS.length - 1;
const SALARY = [2, 3, 5, 7, 9, 11]; // per year, full time
const STRESS = [0, 1, 1, 2, 2, 3]; // energy lost per period
const BRANCH_NAME: Record<Branch, string> = { craft: "Profession", people: "People", biz: "Business" };
const SKILL_NAMES: Record<Branch, string[]> = {
  craft: ["Core skills", "Advanced skills", "Mastery"],
  people: ["Communication", "Team leading", "Leadership"],
  biz: ["Budgeting", "Networking", "Entrepreneurship"],
};
const SKILL_COST = [
  { time: 1, money: 2, energy: 1 },
  { time: 2, money: 4, energy: 1 },
  { time: 2, money: 6, energy: 2 },
];
type Skills = Record<Branch, number>;

/** Skills a level needs: [profession, people, business]; level 5 needs people 3 OR business 2. */
function missingFor(sk: Skills, level: number): string {
  const need: string[] = [];
  const craft = [0, 0, 1, 2, 2, 3][level] ?? 3;
  if (sk.craft < craft) need.push(`${BRANCH_NAME.craft} ${craft}`);
  if (level === 4 && sk.people < 2) need.push("People 2");
  if (level === 5 && sk.people < 3 && sk.biz < 2) need.push("People 3 or Business 2");
  return need.length ? `Needs skills: ${need.join(", ")}` : "";
}

/** Skills a player starts with at a given level (so the start is consistent). */
function startSkills(level: number): Skills {
  return [
    { craft: 0, people: 0, biz: 0 },
    { craft: 0, people: 0, biz: 0 },
    { craft: 1, people: 0, biz: 0 },
    { craft: 2, people: 0, biz: 0 },
    { craft: 2, people: 2, biz: 0 },
    { craft: 3, people: 3, biz: 0 },
  ][level];
}

const maxStartLevel = (age: number) => Math.max(0, Math.min(TOP, Math.floor((age - 18) / 5)));

function salaryOf(work: Work, level: number): number {
  if (work === "full") return SALARY[level];
  if (work === "part") return Math.ceil(SALARY[level] / 2);
  if (work === "business") return SALARY[level] + 3;
  return 0;
}

function stressOf(work: Work, level: number): number {
  if (work === "full") return STRESS[level];
  if (work === "part") return Math.max(-1, STRESS[level] - 2);
  if (work === "business") return Math.min(3, STRESS[level] + 1);
  if (work === "retired") return -1;
  return 0;
}

// --- Periods, time, money ---------------------------------------------------------

const PERIOD_YEARS = 5;
const RETIRE = 65;
const MIN_AGE = 18;
const MAX_AGE = 45;
const TIME = 4; // personal time per player per period
const SHARED_TIME = 8; // shared time per period
const SHARED_DRAWS = 2; // each shared deck can be opened twice a period
const MAX_ENERGY = 10;
const MAX_CLOSENESS = 10;
const RENT = 2; // per year without an own home
const LIVING = 2; // per year, everyday costs for the household
const KID_COST = 2; // per year per child at home
const REST = 2; // energy back each period
const KID_HOME_YEARS = 20; // a child lives at home until 20
const MAX_KIDS = 3;
const DRIFT = 2; // closeness lost per period to everyday life
const INTEREST = 0.1; // on debt, per period

// --- Vision ---------------------------------------------------------------------

type Cat = "career" | "family" | "home" | "travel" | "growth";
const CATS: Cat[] = ["career", "family", "home", "travel", "growth"];
const CAT_NAME: Record<Cat, string> = {
  career: "Career & success",
  family: "Family & relationships",
  home: "Home & financial security",
  travel: "Travel & experiences",
  growth: "Personal growth & freedom",
};
const VISION_STEP = 10;

// --- State --------------------------------------------------------------------

interface Note {
  p: number; // period
  t: string;
  tone?: "good" | "bad";
}

interface Setup {
  age: number;
  profession: string;
  position: string;
  level: number;
  ambition: string;
  vision: Record<Cat, number>;
  ready: boolean;
}

interface PlayerState {
  startAge: number;
  profession: string;
  position: string;
  ambition: string;
  vision: Record<Cat, number>;
  energy: number;
  level: number;
  bestLevel: number;
  startLevel: number;
  skills: Skills;
  work: Work;
  pension: number; // per year once retired
  time: number;
  hobby: string | null;
  memories: Note[];
  offer: { deck: Deck; cards: string[] } | null;
  drawn: Deck[];
  ready: boolean;
  leave: number; // time units lost next period (new baby)
  stats: { travel: number; hobbies: number; skills: number; business: boolean; energy: number[] };
}

interface SharedOffer {
  deck: Deck;
  by: string;
  cards: string[];
  proposed: string | null;
  proposedBy: string | null;
}

interface Final {
  stability: { points: number; title: string; text: string };
  closeness: { pct: number; title: string; text: string };
  visions: Record<string, { pct: number; parts: { cat: Cat; name: string; weight: number; got: number }[] }>;
}

interface State {
  phase: "lobby" | "setup" | "play" | "over";
  startYear: number;
  setup: Record<string, Setup>;
  periods: number;
  totalYears: number;
  period: number;
  money: number;
  stability: number;
  closeness: number;
  closeHist: number[];
  sharedTime: number;
  home: string | null;
  kids: number[]; // birth years
  pet: string | null;
  together: string | null;
  married: boolean;
  done: string[]; // once-only cards already used
  trips: string[]; // this period, become keepsakes at the end
  tripCount: number;
  keepsakes: Note[];
  sharedDrawn: Deck[];
  sharedOffer: SharedOffer | null;
  event: { name: string; text: string; tone: "good" | "bad" | "" } | null;
  report: { seq: number; title: string; lines: Note[] } | null;
  log: Note[];
  eventDeck: string[];
  players: Record<string, PlayerState>;
  final: Final | null;
}

function newSetup(): Setup {
  return { age: 27, profession: "", position: "", level: 1, ambition: "", vision: { career: 0, family: 0, home: 0, travel: 0, growth: 0 }, ready: false };
}

function fresh(): State {
  return {
    phase: "lobby", startYear: new Date().getFullYear(), setup: {}, periods: 8, totalYears: 38, period: 1,
    money: 5, stability: 0, closeness: 5, closeHist: [], sharedTime: SHARED_TIME,
    home: null, kids: [], pet: null, together: null, married: false, done: [], trips: [], tripCount: 0, keepsakes: [],
    sharedDrawn: [], sharedOffer: null, event: null, report: null, log: [],
    eventDeck: [], players: {}, final: null,
  };
}

const clamp = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));

// --- Calendar -----------------------------------------------------------------------

// Periods are 5 years; the last one takes what's left (3 to 7 years), so no period is tiny.
const yearsOf = (s: State, p: number) => (p < s.periods ? PERIOD_YEARS : s.totalYears - PERIOD_YEARS * (s.periods - 1));
const yearStart = (s: State, p: number) => s.startYear + PERIOD_YEARS * (p - 1);
const ageAt = (s: State, pid: string, p = s.period) => s.players[pid].startAge + PERIOD_YEARS * (p - 1);
const coupleAge = (s: State, all: string[]) => Math.floor(all.reduce((a, id) => a + ageAt(s, id), 0) / all.length);
/** 1..8 for the picture (sky colour / sun): how far through the couple's life we are. */
const stage = (s: State) => clamp(1 + Math.floor(((s.period - 1) / Math.max(1, s.periods - 1)) * 7), 1, 8);

// --- Events -------------------------------------------------------------------

interface Ev {
  id: string;
  name: string;
  from?: number; // life stage, couple's average age
  to?: number;
  tone: "good" | "bad" | "";
  when?: (s: State, ids: string[]) => boolean;
  /** Mutates s. Returns the text shown. `who` is a random player (or one fitting `pick`). */
  apply: (s: State, who: string, name: (id: string) => string, ids: string[]) => string;
  pick?: (s: State, id: string) => boolean;
}

const kidAge = (s: State, b: number) => yearStart(s, s.period) - b;
const activeKids = (s: State) => s.kids.filter((b) => kidAge(s, b) < KID_HOME_YEARS).length;
const grownKids = (s: State) => s.kids.filter((b) => kidAge(s, b) >= KID_HOME_YEARS).length;
const energy = (s: State, id: string, d: number) => (s.players[id].energy = clamp(s.players[id].energy + d, 0, MAX_ENERGY));
const close = (s: State, d: number) => (s.closeness = clamp(s.closeness + d, 0, MAX_CLOSENESS));
const working = (p: PlayerState) => p.work === "full" || p.work === "part" || p.work === "business";
const employed = (p: PlayerState) => p.work === "full" || p.work === "part";
const canPromote = (p: PlayerState) => (p.work === "full" || p.work === "business") && p.level < TOP && missingFor(p.skills, p.level + 1) === "";
const jobTitle = (p: PlayerState) => `${p.position} ${p.profession}`.trim();

function setLevel(p: PlayerState, level: number) {
  p.level = level;
  p.bestLevel = Math.max(p.bestLevel, level);
  p.position = LEVELS[level];
}

const EVENTS: Ev[] = [
  { id: "promotion", name: "Promotion!", tone: "good", pick: (s, id) => canPromote(s.players[id]),
    apply: (s, who, n) => { const p = s.players[who]; setLevel(p, p.level + 1); s.money += 4; p.memories.push({ p: s.period, t: `Became ${jobTitle(p)}` }); return `${n(who)} is promoted to ${p.position.toLowerCase()}: +4 money and a higher salary.`; } },
  { id: "layoffs", name: "Layoffs", tone: "bad", from: 2, pick: (s, id) => employed(s.players[id]),
    apply: (s, who, n) => { const p = s.players[who]; p.memories.push({ p: s.period, t: `Worked as ${jobTitle(p)}` }); p.work = "none"; energy(s, who, -1); return `${n(who)} loses their job. No salary until a new one is found (career deck).`; } },
  { id: "inheritance", name: "Inheritance", tone: "good", from: 3,
    apply: (s) => { s.money += 12; return "A distant aunt leaves you 12 money."; } },
  { id: "car", name: "The car breaks down", tone: "bad",
    apply: (s) => { s.money -= 4; return "Repairs cost 4 money."; } },
  { id: "flu", name: "Flu season", tone: "bad",
    apply: (s, _w, _n, ids) => { ids.forEach((id) => energy(s, id, -2)); return "You both catch the flu: -2 energy each."; } },
  { id: "pipe", name: "Burst pipe", tone: "bad",
    apply: (s) => { const cost = s.home ? 5 : 1; s.money -= cost; return s.home ? "Water everywhere. Fixing it costs 5 money." : "The landlord pays most of it. You lose 1 money."; } },
  { id: "bonus", name: "Bonus at work", tone: "good", pick: (s, id) => working(s.players[id]),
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
  { id: "surprise", name: "Surprise!", tone: "good", from: 2, to: 4, when: (s, ids) => s.kids.length < MAX_KIDS && ids.every((id) => ageAt(s, id) <= 44),
    apply: (s, _w, _n, ids) => { addKid(s, ids, yearStart(s, s.period) + Math.min(2, yearsOf(s, s.period) - 1)); s.keepsakes.push({ p: s.period, t: "Surprise baby" }); s.stability += 1; return "An unplanned baby is on the way! +1 stability. Next period you each have 1 less personal time."; } },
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
  { id: "jealous", name: "Too busy", tone: "bad", when: (s, ids) => ids.some((id) => stressOf(s.players[id].work, s.players[id].level) >= 3),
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

function addKid(s: State, all: string[], born: number) {
  s.kids.push(born);
  all.forEach((id) => (s.players[id].leave = 1));
}

/** Career moves and skills are built per player: they depend on level, skills and work. */
function dynCard(s: State, id: string, pid: string): Card | null {
  const p = s.players[pid];
  if (!p) return null;
  const L = p.level;
  const base = { from: 1, to: 8 };
  const job = (work: Work, level: number) => `${LEVELS[level]} ${p.profession} - ${salaryOf(work, level)}/yr`;
  if (id.startsWith("sk_")) {
    const br = id.slice(3) as Branch;
    if (!BRANCHES.includes(br)) return null;
    const tier = p.skills[br];
    if (tier >= 3) return null;
    const unlock = [1, 2, 3, 4, 5].find((lv) => lv > L && missingFor(p.skills, lv) !== "" && missingFor({ ...p.skills, [br]: tier + 1 }, lv) === "");
    return {
      ...base, id, deck: "learning", name: SKILL_NAMES[br][tier], ...SKILL_COST[tier], skill: true,
      sub: `${BRANCH_NAME[br]} skill ${tier + 1} of 3${br === "craft" ? ` (${p.profession})` : ""}`,
      note: br === "biz" && tier + 1 === 2 ? "Lets you start your own business" : unlock !== undefined ? `Opens the way to ${LEVELS[unlock].toLowerCase()}` : br === "craft" ? "Profession skills reset if you change profession" : "Stays with you if you change profession",
    };
  }
  switch (id) {
    case "promote": {
      const nl = Math.min(TOP, L + 1);
      return { ...base, id, deck: "career", name: p.work === "business" ? "Grow the business" : `Go for ${LEVELS[nl].toLowerCase()}`, time: 2, energy: 2,
        salary: salaryOf(p.work, nl), stress: stressOf(p.work, nl), sub: job(p.work, nl), note: missingFor(p.skills, nl) || "You have the skills for it" };
    }
    case "newjob":
      return { ...base, id, deck: "career", name: "Find a new job", time: 1, energy: 1, salary: salaryOf("full", L), stress: stressOf("full", L), sub: job("full", L) };
    case "parttime":
      return { ...base, id, deck: "career", name: "Go part-time", time: 1, salary: salaryOf("part", L), stress: stressOf("part", L), sub: `Half the pay, much less stress`, note: "You can go back to full time later" };
    case "fulltime":
      return { ...base, id, deck: "career", name: "Back to full time", time: 1, energy: 1, salary: salaryOf("full", L), stress: stressOf("full", L), sub: job("full", L) };
    case "ownbiz":
      return { ...base, id, deck: "career", name: "Start your own business", time: 3, money: 10, energy: 2, salary: salaryOf("business", L), stress: stressOf("business", L),
        sub: `Your ${p.profession} business - ${salaryOf("business", L)}/yr`, note: p.skills.biz >= 2 ? "More money, more stress" : "Needs skills: Business 2" };
    case "employee":
      return { ...base, id, deck: "career", name: "Close the business", time: 1, salary: salaryOf("full", L), stress: stressOf("full", L), sub: `Back to a job: ${job("full", L)}` };
    case "switch":
      return { ...base, id, deck: "career", name: "Change profession", time: 3, money: 5, energy: 2, salary: salaryOf("full", Math.min(L, 1)), stress: stressOf("full", Math.min(L, 1)),
        sub: "Retrain for a new field", note: `You start again as ${L >= 1 ? "junior" : "trainee"}. People and business skills stay; profession skills restart.` };
  }
  return null;
}

const CAREER_IDS = ["promote", "newjob", "parttime", "fulltime", "ownbiz", "employee", "switch"];
const SKILL_IDS = BRANCHES.map((b) => `sk_${b}`);

function cardOf(s: State, id: string, pid: string): Card | null {
  return CARD[id] ?? dynCard(s, id, pid);
}

/** Can this card be offered at all right now (age, once, needs)? */
function eligible(s: State, k: Card, pid: string, all: string[]): boolean {
  const p = s.players[pid];
  const shared = SHARED.includes(k.deck);
  const age = shared ? coupleAge(s, all) : ageAt(s, pid);
  if (age < ageFrom(k.from) || age > ageTo(k.to)) return false;
  if (k.once && s.done.includes(k.id)) return false;
  if (k.deck === "career") {
    switch (k.id) {
      case "promote": return (p.work === "full" || p.work === "business") && p.level < TOP;
      case "newjob": return p.work === "none";
      case "parttime": return p.work === "full";
      case "fulltime": return p.work === "part";
      case "ownbiz": return employed(p);
      case "employee": return p.work === "business";
      case "switch": return p.work !== "retired";
    }
  }
  if (k.deck === "hobby" && p.hobby === k.id) return false;
  if (k.deck === "home" && s.home === k.id) return false;
  if (k.deck === "together" && s.together === k.id) return false;
  if (k.marry && s.married) return false;
  if (k.child && s.kids.length >= MAX_KIDS) return false;
  if (k.child && all.some((id) => ageAt(s, id) > 44)) return false;
  if (k.pet && s.pet) return false;
  if (k.needs === "home" && !s.home) return false;
  if (k.needs === "kid" && activeKids(s) === 0) return false;
  if (k.needs === "grownKid" && grownKids(s) === 0) return false;
  if (k.needs === "married" && !s.married) return false;
  return true;
}

function pool(s: State, deck: Deck, pid: string, all: string[]): Card[] {
  let cards: (Card | null)[];
  if (deck === "career") cards = CAREER_IDS.map((id) => dynCard(s, id, pid));
  else if (deck === "learning") cards = SKILL_IDS.map((id) => dynCard(s, id, pid));
  else cards = CARDS.filter((k) => k.deck === deck);
  return cards.filter((k): k is Card => !!k && eligible(s, k, pid, all));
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
  if (price(s, k) > Math.max(0, s.money)) return "Not enough money";
  const e = k.energy ?? 0;
  if (shared) {
    if (all.some((id) => s.players[id].energy < e)) return "Not enough energy";
  } else if (s.players[pid].energy < e) return "Not enough energy";
  const p = s.players[pid];
  if (k.id === "promote") return missingFor(p.skills, p.level + 1);
  if (k.id === "ownbiz" && p.skills.biz < 2) return "Needs skills: Business 2";
  return "";
}

function draw(s: State, deck: Deck, pid: string, ctx: Ctx, all: string[]): string[] {
  return ctx.shuffle(pool(s, deck, pid, all)).slice(0, 3).map((k) => k.id);
}

function nextEvent(s: State, ctx: Ctx, all: string[]): Ev {
  const age = coupleAge(s, all);
  for (let tries = 0; tries < 2; tries++) {
    if (s.eventDeck.length === 0) s.eventDeck = ctx.shuffle(EVENTS.map((e) => e.id));
    const idx = s.eventDeck.findIndex((id) => {
      const e = EVENT[id];
      if (e.from && age < ageFrom(e.from)) return false;
      if (e.to && age > ageTo(e.to)) return false;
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
  const y = yearsOf(s, s.period);
  const pn = s.period;
  s.sharedTime = SHARED_TIME;
  s.sharedDrawn = [];
  s.sharedOffer = null;
  s.trips = [];

  // Income: salary for the working years, pension after 65.
  let income = 0;
  const parts: string[] = [];
  for (const id of all) {
    const p = s.players[id];
    const workYears = p.work === "retired" ? 0 : clamp(RETIRE - ageAt(s, id), 0, y);
    const sal = salaryOf(p.work, p.level) * workYears;
    const pension = (p.work === "retired" ? p.pension : Math.max(1, Math.floor(salaryOf(p.work, p.level) / 2))) * (y - workYears);
    income += sal + pension;
    if (sal || pension) parts.push(`${n(id)} ${sal + pension}${pension ? " (pension)" : ""}`);
  }
  const living = LIVING * y;
  const rent = s.home ? 0 : RENT * y;
  const kids = activeKids(s) * KID_COST * y;
  s.money += income - living - rent - kids;
  const costs = [`living ${living}`, rent ? `rent ${rent}` : "", kids ? `kids ${kids}` : ""].filter(Boolean).join(", ");
  lines.push({ p: pn, t: `${yearStart(s, pn)}-${yearStart(s, pn) + y}: income +${income}${parts.length ? ` (${parts.join(", ")})` : ""}. Costs: ${costs}.` });

  // Energy and time
  for (const id of all) {
    const p = s.players[id];
    p.time = TIME - p.leave;
    if (p.leave) lines.push({ p: pn, t: `${n(id)} is on parental leave: ${p.time} personal time.` });
    p.leave = 0;
    p.drawn = [];
    p.offer = null;
    p.ready = false;
    let d = REST;
    d -= stressOf(p.work, p.level);
    d += CARD[p.hobby ?? ""]?.perEnergy ?? 0;
    d += CARD[s.together ?? ""]?.perEnergy ?? 0;
    d += CARD[s.pet ?? ""]?.perEnergy ?? 0;
    if (activeKids(s) > 0) d -= Math.min(2, activeKids(s));
    energy(s, id, d);
  }
  const tc = CARD[s.together ?? ""]?.perCloseness ?? 0;
  if (tc) {
    close(s, tc);
    lines.push({ p: pn, t: `${CARD[s.together!].name}: +${tc} closeness.`, tone: "good" });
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
  const y = yearsOf(s, p);
  const add = (t: string, tone?: "good" | "bad") => {
    lines.push({ p, t, tone });
    log(s, t, tone);
  };

  const ev = runEvent(s, ctx, all);
  add(`${ev.name}: ${ev.text}`, ev.tone || undefined);

  close(s, -DRIFT);
  add(`Everyday life wears on you: -${DRIFT} closeness.`, "bad");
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
    const interest = Math.ceil(-s.money * INTEREST);
    s.money -= interest;
    s.stability -= 1;
    add(`You're in debt: ${interest} interest and -1 stability.`, "bad");
  }
  for (const t of s.trips) s.keepsakes.push({ p, t: CARD[t].name });
  s.trips = [];
  const nextYear = yearStart(s, p) + y;
  for (const b of s.kids) {
    const was = yearStart(s, p) - b;
    const now = nextYear - b;
    if (was < KID_HOME_YEARS && now >= KID_HOME_YEARS) {
      add(`Your child born in ${b} grows up and moves out.`, "good");
      s.keepsakes.push({ p, t: `Child (${b}) moves out` });
    }
  }
  // Retirement at 65: the player keeps playing (hobbies, travel, shared decisions).
  for (const id of all) {
    const pl = s.players[id];
    if (pl.work !== "retired" && ageAt(s, id) + y >= RETIRE) {
      pl.pension = Math.max(1, Math.floor(salaryOf(pl.work, pl.level) / 2));
      pl.memories.push({ p, t: working(pl) ? `Retired as ${jobTitle(pl)}` : "Retired" });
      pl.work = "retired";
      if (p < s.periods) add(`${n(id)} turns ${RETIRE} and retires: pension ${pl.pension}/yr. Still part of every shared decision.`, "good");
    }
  }
  s.closeHist.push(s.closeness);
  for (const id of all) s.players[id].stats.energy.push(s.players[id].energy);

  if (p >= s.periods) {
    s.phase = "over";
    for (const id of all) {
      const pl = s.players[id];
      if (pl.hobby) pl.memories.push({ p, t: CARD[pl.hobby].name });
      pl.offer = null;
    }
    if (s.home) s.keepsakes.push({ p, t: `Retired in your ${CARD[s.home].name.toLowerCase()}` });
    s.final = finalResults(s, all);
    s.report = { seq: (s.report?.seq ?? 0) + 1, title: `${nextYear}: you're both retired!`, lines };
    log(s, "Both of you are retired. The end of the game.");
    return;
  }

  s.period = p + 1;
  startPeriod(s, ctx, lines);
  s.report = { seq: (s.report?.seq ?? 0) + 1, title: `${yearStart(s, p)}-${nextYear} is over`, lines };
  lines.push({ p: s.period, t: `${s.event!.name}: ${s.event!.text}`, tone: s.event!.tone || undefined });
}

// --- Final results -------------------------------------------------------------

const avg = (a: number[]) => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0);

/** How much of each vision category this player achieved, 0-100. */
function fulfilment(s: State, pid: string): Record<Cat, number> {
  const p = s.players[pid];
  const avgClose = avg(s.closeHist);
  const kids = s.kids.length;
  return {
    career: Math.min(100, p.bestLevel * 12 + (p.bestLevel - p.startLevel) * 12 + (p.stats.business ? 20 : 0)),
    family: Math.min(100, (s.married ? 30 : 0) + (kids >= 1 ? 30 : 0) + (kids >= 2 ? 10 : 0) + Math.round(avgClose * 3)),
    home: Math.min(100, (s.home ? 40 : 0) + (s.home && CARD[s.home].big ? 10 : 0) + (s.money >= 0 ? 20 : 0) + Math.round((clamp(s.money, 0, 50) / 50) * 30)),
    travel: Math.min(100, Math.round((p.stats.travel + s.tripCount) * 12.5)),
    growth: Math.min(100, Math.min(50, p.stats.skills * 10) + Math.min(30, p.stats.hobbies * 10) + Math.round(avg(p.stats.energy) * 2)),
  };
}

function finalResults(s: State, all: string[]): Final {
  const per = s.stability / Math.max(1, s.periods);
  const [st, stx] =
    per >= 4 ? ["Rock solid", "A safe home and steady finances for decades."]
    : per >= 2.5 ? ["Secure", "You built a safe, steady life."]
    : per >= 1.5 ? ["Steady enough", "Some wobbles, but the ground held."]
    : per >= 0.5 ? ["Shaky", "Life often felt uncertain."]
    : ["Fragile", "You never quite found firm ground."];
  const pct = Math.round(avg(s.closeHist) * 10);
  const [ct, ctx] =
    pct >= 75 ? ["Inseparable", "Decades of teamwork and warmth."]
    : pct >= 55 ? ["Close", "Solid, warm and full of shared stories."]
    : pct >= 35 ? ["Ups and downs", "You made it together, with a few scars."]
    : ["Two separate lives", "Somewhere along the way you stopped being a team."];
  const visions: Final["visions"] = {};
  for (const id of all) {
    const got = fulfilment(s, id);
    const v = s.players[id].vision;
    const parts = CATS.filter((k) => v[k] > 0).map((k) => ({ cat: k, name: CAT_NAME[k], weight: v[k], got: got[k] }));
    visions[id] = { pct: Math.round(parts.reduce((a, x) => a + (x.weight * x.got) / 100, 0)), parts };
  }
  return { stability: { points: s.stability, title: st, text: stx }, closeness: { pct, title: ct, text: ctx }, visions };
}

// --- Taking cards -------------------------------------------------------------

function applyCard(s: State, k: Card, pid: string, ctx: Ctx, all: string[], text = "") {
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
  if (k.once) s.done.push(k.id);

  const who = n(pid);
  switch (k.deck) {
    case "career": {
      const before = jobTitle(p);
      if (k.id === "promote") {
        setLevel(p, p.level + 1);
        p.memories.push({ p: s.period, t: p.work === "business" ? `Business grows (${p.position.toLowerCase()})` : `Became ${jobTitle(p)}` });
        log(s, `${who} moves up: ${jobTitle(p)} (${salaryOf(p.work, p.level)}/year).`, "good");
      } else if (k.id === "newjob") {
        p.work = "full";
        log(s, `${who} finds a new job as ${jobTitle(p)}.`, "good");
      } else if (k.id === "parttime") {
        p.work = "part";
        log(s, `${who} goes part-time.`);
      } else if (k.id === "fulltime") {
        p.work = "full";
        log(s, `${who} goes back to full time.`);
      } else if (k.id === "ownbiz") {
        p.memories.push({ p: s.period, t: `Worked as ${before}` });
        p.work = "business";
        p.stats.business = true;
        p.memories.push({ p: s.period, t: `Started a ${p.profession} business` });
        log(s, `${who} starts their own business!`, "good");
      } else if (k.id === "employee") {
        p.work = "full";
        p.memories.push({ p: s.period, t: "Closed the business" });
        log(s, `${who} closes the business and takes a job again.`);
      } else if (k.id === "switch") {
        p.memories.push({ p: s.period, t: `Worked as ${before}` });
        p.profession = text;
        p.skills.craft = 0;
        p.work = "full";
        setLevel(p, Math.min(p.level, 1));
        p.memories.push({ p: s.period, t: `Retrained as ${text}` });
        log(s, `${who} changes profession: now ${jobTitle(p)}.`, "good");
      }
      break;
    }
    case "learning": {
      const br = k.id.slice(3) as Branch;
      p.skills[br] += 1;
      p.stats.skills += 1;
      p.memories.push({ p: s.period, t: k.name });
      log(s, `${who} learns: ${k.name} (${BRANCH_NAME[br]} ${p.skills[br]}).`);
      break;
    }
    case "hobby":
      if (p.hobby) p.memories.push({ p: s.period, t: CARD[p.hobby].name });
      p.hobby = k.id;
      p.stats.hobbies += 1;
      log(s, `${who} picks up a new hobby: ${k.name}.`);
      break;
    case "travel":
      p.memories.push({ p: s.period, t: k.name });
      p.stats.travel += 1;
      log(s, `${who}: ${k.name}.`);
      break;
    case "home":
      if (k.id !== "renovate") s.home = k.id;
      log(s, k.id === "renovate" ? "You renovate the home." : `You move into a ${k.name.toLowerCase()}.`, "good");
      break;
    case "family":
      if (k.marry) s.married = true;
      if (k.child) addKid(s, all, yearStart(s, s.period) + Math.floor(ctx.random() * Math.min(3, yearsOf(s, s.period))));
      if (k.pet) s.pet = k.id;
      if (k.marry || k.child || k.pet || k.once) s.keepsakes.push({ p: s.period, t: k.child ? `Baby born in ${s.kids[s.kids.length - 1]}` : k.name });
      log(s, `${k.name}!`, "good");
      break;
    case "trip":
      s.trips.push(k.id);
      s.tripCount += 1;
      log(s, `Together: ${k.name}.`, "good");
      break;
    case "together":
      if (s.together) s.keepsakes.push({ p: s.period, t: CARD[s.together].name });
      s.together = k.id;
      log(s, `New shared hobby: ${k.name}.`, "good");
      break;
  }
}

// --- Setup ----------------------------------------------------------------------

function cleanText(v: unknown, max: number): string {
  return String(v ?? "").replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().slice(0, max);
}

function setupProblem(st: Setup): string {
  if (!st.profession) return "Enter your profession";
  const total = CATS.reduce((a, k) => a + st.vision[k], 0);
  if (total !== 100) return `Your life vision adds up to ${total}% - it must be 100%`;
  return "";
}

function beginGame(s: State, ctx: Ctx) {
  const all = ids(ctx);
  for (const id of all) {
    const st = s.setup[id];
    const level = Math.min(st.level, maxStartLevel(st.age));
    s.players[id] = {
      startAge: st.age, profession: st.profession, position: st.position || LEVELS[level], ambition: st.ambition,
      vision: { ...st.vision }, energy: 7, level, bestLevel: level, startLevel: level, skills: startSkills(level), work: "full", pension: 0,
      time: TIME, hobby: null, memories: [], offer: null, drawn: [], ready: false, leave: 0,
      stats: { travel: 0, hobbies: 0, skills: 0, business: false, energy: [] },
    };
  }
  const youngest = Math.min(...all.map((id) => s.setup[id].age));
  s.totalYears = RETIRE - youngest;
  s.periods = Math.max(1, Math.round(s.totalYears / PERIOD_YEARS));
  // Savings to start with: a little more for older starters.
  s.money = 5 + all.reduce((a, id) => a + Math.floor((s.setup[id].age - MIN_AGE) / 2), 0);
  s.phase = "play";
  s.period = 1;
  const n = nameFn(ctx);
  for (const id of all) {
    const p = s.players[id];
    log(s, `${n(id)} (${p.startAge}, born ${s.startYear - p.startAge}) starts as ${jobTitle(p)}.`);
  }
  const lines: Note[] = [];
  startPeriod(s, ctx, lines);
  s.report = { seq: 1, title: `${s.startYear}: your life together begins`, lines: [
    ...lines,
    { p: 1, t: `${s.event!.name}: ${s.event!.text}`, tone: s.event!.tone || undefined },
  ] };
}

/** Rooms saved by the previous version of this game (no setup step) start over in the lobby. */
function upgrade(s: State): State {
  return s.setup ? s : fresh();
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
    const s: State = JSON.parse(JSON.stringify(upgrade(state)));
    const all = ids(ctx);
    const n = nameFn(ctx);
    const type = action?.type;

    if (type === "start" || type === "restart") {
      if (all.length < 2) throw new RuleError("Waiting for your partner to join");
      if (type === "start" && s.phase !== "lobby") throw new RuleError("Already started");
      if (type === "restart" && s.phase !== "over") throw new RuleError("The game isn't over yet");
      const next = fresh();
      next.phase = "setup";
      next.startYear = s.startYear;
      // A new life keeps what you entered last time (not ready yet).
      for (const id of all) next.setup[id] = { ...(s.setup[id] ?? newSetup()), ready: false };
      return next;
    }

    if (s.phase === "lobby") throw new RuleError("The game hasn't started yet");
    if (s.phase === "over") throw new RuleError("The game is over");

    if (s.phase === "setup") {
      const st = s.setup[playerId];
      if (!st) throw new RuleError("You're not in this game");
      switch (type) {
        case "year": {
          const y = Math.round(Number(action.year));
          if (!Number.isFinite(y) || y < 1950 || y > 2100) throw new RuleError("Pick a year between 1950 and 2100");
          s.startYear = y;
          return s;
        }
        case "setup": {
          if (st.ready) throw new RuleError("Tap Change first");
          if (action.age !== undefined) {
            const a = Math.round(Number(action.age));
            if (!Number.isFinite(a) || a < MIN_AGE || a > MAX_AGE) throw new RuleError(`Starting age is ${MIN_AGE} to ${MAX_AGE}`);
            st.age = a;
            st.level = Math.min(st.level, maxStartLevel(a));
          }
          if (action.level !== undefined) {
            const l = Math.round(Number(action.level));
            if (!Number.isFinite(l) || l < 0 || l > TOP) throw new RuleError("Unknown level");
            if (l > maxStartLevel(st.age)) throw new RuleError(`At ${st.age} you can start at most as ${LEVELS[maxStartLevel(st.age)].toLowerCase()}`);
            st.level = l;
          }
          if (action.profession !== undefined) st.profession = cleanText(action.profession, 32);
          if (action.position !== undefined) st.position = cleanText(action.position, 32);
          if (action.ambition !== undefined) st.ambition = cleanText(action.ambition, 80);
          if (action.cat !== undefined) {
            const cat = action.cat as Cat;
            if (!CATS.includes(cat)) throw new RuleError("Unknown category");
            const d = Math.sign(Number(action.delta)) * VISION_STEP;
            const total = CATS.reduce((a, k) => a + st.vision[k], 0);
            if (d > 0 && total + d > 100) throw new RuleError("All 100% is handed out - take some from another category first");
            st.vision[cat] = clamp(st.vision[cat] + d, 0, 100);
          }
          return s;
        }
        case "setupReady": {
          if (!action.on) {
            st.ready = false;
            return s;
          }
          const why = setupProblem(st);
          if (why) throw new RuleError(why);
          st.ready = true;
          if (all.every((id) => s.setup[id]?.ready)) beginGame(s, ctx);
          return s;
        }
      }
      throw new RuleError("Not now");
    }

    const me = s.players[playerId];
    if (!me) throw new RuleError("You're not in this game");

    switch (type) {
      case "draw": {
        if (me.ready) throw new RuleError("You've ended this period - tap Not yet first");
        const deck = action.deck as Deck;
        if (PERSONAL.includes(deck)) {
          if (me.offer) throw new RuleError("Decide on your open cards first");
          if (me.drawn.includes(deck)) throw new RuleError("You've already drawn from this deck this period");
          if (me.time <= 0) throw new RuleError("No personal time left this period");
          if (deck === "career" && me.work === "retired") throw new RuleError("You're retired - enjoy it!");
          const cards = draw(s, deck, playerId, ctx, all);
          if (cards.length === 0) throw new RuleError("Nothing on offer here right now");
          me.drawn.push(deck);
          me.offer = { deck, cards };
          return s;
        }
        if (SHARED.includes(deck)) {
          if (s.sharedOffer) throw new RuleError("Decide on the open shared cards first");
          if (s.sharedDrawn.filter((d) => d === deck).length >= SHARED_DRAWS) throw new RuleError(`You've opened this deck ${SHARED_DRAWS} times this period`);
          if (s.sharedTime <= 0) throw new RuleError("No shared time left this period");
          const cards = draw(s, deck, playerId, ctx, all);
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
        const k = cardOf(s, action.card, playerId);
        if (!k) throw new RuleError("That card isn't available any more");
        const why = blocker(s, k, playerId, all);
        if (why) throw new RuleError(why);
        let text = "";
        if (k.id === "switch") {
          text = cleanText(action.text, 32);
          if (!text) throw new RuleError("Enter your new profession");
        }
        me.offer = null;
        applyCard(s, k, playerId, ctx, all, text);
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
          // Saying no is allowed and costs nothing; the other cards stay open.
          o.cards = o.cards.filter((c) => c !== o.proposed);
          log(s, `${n(playerId)} would rather not do ${k.name.toLowerCase()}.`);
          o.proposed = null;
          o.proposedBy = null;
          if (o.cards.length === 0) s.sharedOffer = null;
        }
        return s;
      }

      case "skipShared": {
        const o = s.sharedOffer;
        if (!o) throw new RuleError("No open shared cards");
        if (o.proposed) throw new RuleError("Answer the proposal first");
        s.sharedOffer = null;
        return s;
      }

      case "ready": {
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
    const s = upgrade(state);
    const all = ids(ctx);
    const partner = all.find((id) => id !== playerId) ?? "";
    const over = s.phase === "over";
    const cardView = (id: string, pid: string) => {
      const k = cardOf(s, id, pid);
      if (!k) return { id, deck: "career", name: "(gone)", time: 0, money: 0, listMoney: 0, energy: 0, fx: [], note: "", ok: false, why: "Not available any more" };
      const why = s.phase === "play" ? blocker(s, k, pid, all) : "";
      return {
        id: k.id, deck: k.deck, name: k.name, time: k.time, once: !!k.once,
        money: price(s, k), listMoney: k.money ?? 0, energy: k.energy ?? 0,
        salary: k.salary ?? null, sub: k.sub ?? "",
        fx: effects(k), note: k.note ?? (k.deck === "home" && k.id !== "renovate" && s.home ? `Old home sells for ${homeResale(s)}` : ""),
        ok: why === "", why,
      };
    };
    const short = (id: string | null) => (id ? cardView(id, playerId) : null);

    if (s.phase === "lobby" || s.phase === "setup") {
      const setups: Record<string, unknown> = {};
      for (const id of all) {
        const st = s.setup[id];
        if (!st) continue;
        // The partner's vision is secret; everything else on the setup is open.
        setups[id] = id === playerId
          ? { ...st, total: CATS.reduce((a, k) => a + st.vision[k], 0), maxLevel: maxStartLevel(st.age), problem: setupProblem(st) }
          : { age: st.age, profession: st.profession, position: st.position, level: st.level, ready: st.ready };
      }
      return {
        phase: s.phase, me: playerId, partner, startYear: s.startYear, setups,
        levels: LEVELS, cats: CATS.map((k) => ({ id: k, name: CAT_NAME[k] })), step: VISION_STEP,
        minAge: MIN_AGE, maxAge: MAX_AGE,
      };
    }

    const players: Record<string, unknown> = {};
    for (const id of all) {
      const p = s.players[id];
      if (!p) continue;
      const a = ageAt(s, id);
      players[id] = {
        energy: p.energy, level: p.level, levelName: LEVELS[p.level], time: p.time, ready: p.ready, drawn: p.drawn, leave: p.leave,
        age: a, ageEnd: a + yearsOf(s, s.period), born: s.startYear - p.startAge,
        profession: p.profession, position: p.position, title: jobTitle(p), ambition: p.ambition,
        work: p.work, salary: salaryOf(p.work, p.level), pension: p.pension, skills: p.skills,
        hobby: p.hobby ? cardView(p.hobby, id) : null,
        offer: p.offer ? { deck: p.offer.deck, cards: p.offer.cards.map((c) => cardView(c, id)) } : null,
        memories: p.memories,
        vision: id === playerId || over ? CATS.filter((k) => p.vision[k] > 0).map((k) => ({ id: k, name: CAT_NAME[k], weight: p.vision[k] })) : null,
      };
    }
    const timeline = [];
    for (let p = 1; p <= s.periods; p++) {
      timeline.push({ p, from: yearStart(s, p), to: yearStart(s, p) + yearsOf(s, p),
        ages: Object.fromEntries(all.filter((id) => s.players[id]).map((id) => [id, ageAt(s, id, p)])) });
    }
    const o = s.sharedOffer;
    const y0 = yearStart(s, s.period);
    return {
      phase: s.phase,
      period: s.period,
      periods: s.periods,
      stage: stage(s),
      years: yearsOf(s, s.period),
      yearFrom: y0,
      yearTo: y0 + yearsOf(s, s.period),
      timeline,
      me: playerId,
      partner,
      money: s.money,
      stability: s.stability,
      closeness: s.closeness,
      sharedTime: s.sharedTime,
      timePerPool: TIME,
      sharedPerPeriod: SHARED_TIME,
      sharedDraws: SHARED_DRAWS,
      home: short(s.home),
      together: short(s.together),
      pet: short(s.pet),
      kids: activeKids(s),
      grownKids: grownKids(s),
      kidAges: s.kids.map((b) => kidAge(s, b)),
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
      // Decks with nothing to offer right now (e.g. all skills learned).
      emptyDecks: s.phase === "play" && s.players[playerId]
        ? [...PERSONAL, ...SHARED].filter((d) => pool(s, d, playerId, all).length === 0)
        : [],
      final: s.final,
    };
  },
};

/** Short effect list for display: k = what, v = amount, per = every period. */
function effects(k: Card): { k: string; v: number; per?: boolean }[] {
  const fx: { k: string; v: number; per?: boolean }[] = [];
  if (k.salary !== undefined) fx.push({ k: "salary", v: k.salary });
  if (k.stress) fx.push({ k: "energy", v: -k.stress, per: true });
  if (k.skill) fx.push({ k: "skill", v: 1 });
  if (k.gain) fx.push({ k: "energy", v: k.gain });
  if (k.closeness) fx.push({ k: "closeness", v: k.closeness });
  if (k.stability) fx.push({ k: "stability", v: k.stability });
  if (k.perEnergy) fx.push({ k: "energy", v: k.perEnergy, per: true });
  if (k.perCloseness) fx.push({ k: "closeness", v: k.perCloseness, per: true });
  if (k.perStability) fx.push({ k: "stability", v: k.perStability, per: true });
  if (k.child) fx.push({ k: "child", v: 1 });
  return fx;
}
