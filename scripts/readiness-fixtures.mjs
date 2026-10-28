// Writes NutriFlowAppTests/Fixtures/readiness-parity.json: scenarios run through the website's
// readiness formula, which ReadinessParityTests replays against the Swift port.
//
// Run from this repo, with the website checked out next to it (../nutriflow):
//   TZ=America/New_York node scripts/readiness-fixtures.mjs
import { writeFileSync } from 'node:fs';
import { calculateReadinessScore } from '../../nutriflow/shared/readinessScore.js';

if (process.env.TZ !== 'America/New_York') {
  throw new Error('Run with TZ=America/New_York (the Swift test uses the same time zone).');
}

// A small seeded generator, so the fixtures only change when the scenarios do.
let seed = 20261027;
const random = () => {
  seed = (seed * 1664525 + 1013904223) % 4294967296;
  return seed / 4294967296;
};
const pick = (items) => items[Math.floor(random() * items.length)];
const between = (low, high) => low + random() * (high - low);

const hoursBefore = (now, hours) => new Date(now.getTime() - hours * 3600000).toISOString();

function randomScenario(index) {
  const now = new Date(Date.UTC(2026, pick([0, 2, 5, 9, 10]), 1 + Math.floor(random() * 27), Math.floor(random() * 24), Math.floor(random() * 60)));
  const meals = Array.from({ length: Math.floor(random() * 14) }, () => ({
    date: hoursBefore(now, between(-6, 24 * 6)),
    calories: Math.round(between(0, 1200) * 10) / 10,
    protein: Math.round(between(0, 70) * 10) / 10,
  }));
  const workouts = Array.from({ length: Math.floor(random() * 7) }, () => ({
    date: hoursBefore(now, between(-8, 24 * 9)),
    duration: pick([15, 30, 45, 60, 75, 90]),
    intensity: pick(['Low', 'Medium', 'High', null]),
  }));
  const checkIn = random() < 0.6
    ? {
        sleepHours: pick([3, 4.5, 5, 5.5, 6, 6.5, 7, 8, 9, 9.5, 11]),
        energy: 1 + Math.floor(random() * 5),
        soreness: 1 + Math.floor(random() * 5),
        waterCups: Math.floor(random() * 12),
        // Measured by Apple Health on some days, including the edges of each threshold.
        hrvChange: pick([null, null, -31.6, -15, -14.9, -8, -7.9, 0, 7.9, 8, 22.4]),
        restingHrChange: pick([null, null, -3, 4.9, 5, 9.2]),
      }
    : null;
  return { name: `random ${index}`, now: now.toISOString(), meals, workouts, checkIn };
}

const fixed = [
  { name: 'nothing logged', now: '2026-10-27T13:00:00.000Z', meals: [], workouts: [], checkIn: null },
  {
    name: 'check-in only, short sleep and sore',
    now: '2026-10-27T11:00:00.000Z',
    meals: [],
    workouts: [],
    checkIn: { sleepHours: 5, energy: 2, soreness: 4, waterCups: 2 },
  },
  {
    name: 'a strong week, well fed',
    now: '2026-10-27T15:00:00.000Z',
    meals: [0, 1, 2, 3, 4, 5].flatMap((day) => [
      { date: `2026-10-${String(27 - day).padStart(2, '0')}T12:00:00.000Z`, calories: 800, protein: 45 },
      { date: `2026-10-${String(27 - day).padStart(2, '0')}T17:30:00.000Z`, calories: 750.5, protein: 40.5 },
      { date: `2026-10-${String(27 - day).padStart(2, '0')}T23:00:00.000Z`, calories: 700, protein: 42 },
    ]),
    workouts: [
      { date: '2026-10-25T16:00:00.000Z', duration: 60, intensity: 'Medium' },
      { date: '2026-10-23T16:00:00.000Z', duration: 45, intensity: 'High' },
      { date: '2026-10-21T16:00:00.000Z', duration: 50, intensity: 'Low' },
    ],
    checkIn: { sleepHours: 8, energy: 5, soreness: 1, waterCups: 8 },
  },
  {
    name: 'hard sessions back to back',
    now: '2026-10-27T14:00:00.000Z',
    meals: [{ date: '2026-10-27T12:00:00.000Z', calories: 500, protein: 20 }],
    workouts: [
      { date: '2026-10-27T10:00:00.000Z', duration: 90, intensity: 'High' },
      { date: '2026-10-26T22:00:00.000Z', duration: 80, intensity: 'Medium' },
      { date: '2026-10-25T22:00:00.000Z', duration: 60, intensity: 'High' },
    ],
    checkIn: null,
  },
  {
    name: 'today stored at noon, checked in at 7am',
    now: '2026-10-27T11:00:00.000Z',
    meals: [{ date: '2026-10-27T16:00:00.000Z', calories: 400, protein: 30 }],
    workouts: [{ date: '2026-10-27T16:00:00.000Z', duration: 30, intensity: 'Low' }],
    checkIn: { sleepHours: 7.5, energy: 4, soreness: 2, waterCups: 3 },
  },
  {
    name: 'across the end of daylight saving',
    now: '2026-11-02T14:00:00.000Z',
    meals: [
      { date: '2026-11-01T05:30:00.000Z', calories: 600, protein: 35 },
      { date: '2026-10-31T17:00:00.000Z', calories: 900, protein: 50 },
      { date: '2026-11-02T13:00:00.000Z', calories: 450, protein: 25 },
    ],
    workouts: [{ date: '2026-11-01T06:30:00.000Z', duration: 75, intensity: null }],
    checkIn: { sleepHours: 9.5, energy: 3, soreness: 3, waterCups: 10 },
  },
  {
    name: 'across the start of daylight saving',
    now: '2026-03-09T13:00:00.000Z',
    meals: [
      { date: '2026-03-08T06:30:00.000Z', calories: 1900, protein: 120 },
      { date: '2026-03-07T04:59:00.000Z', calories: 300, protein: 10 },
    ],
    workouts: [{ date: '2026-03-08T07:30:00.000Z', duration: 40, intensity: 'High' }],
    checkIn: null,
  },
  {
    name: 'late-night meals sit on their local day',
    now: '2026-10-27T03:30:00.000Z',
    meals: [
      { date: '2026-10-27T03:00:00.000Z', calories: 650, protein: 30 },
      { date: '2026-10-26T04:10:00.000Z', calories: 1200, protein: 80 },
    ],
    workouts: [],
    checkIn: { sleepHours: 6, energy: 1, soreness: 5, waterCups: 0 },
  },
];

const scenarios = [...fixed, ...Array.from({ length: 64 }, (_, i) => randomScenario(i + 1))].map((scenario) => ({
  ...scenario,
  expected: calculateReadinessScore({
    diets: scenario.meals,
    workouts: scenario.workouts,
    checkIn: scenario.checkIn,
    now: new Date(scenario.now),
  }),
}));

const out = new URL('../NutriFlowAppTests/Fixtures/readiness-parity.json', import.meta.url);
writeFileSync(out, `${JSON.stringify({ timeZone: process.env.TZ, scenarios }, null, 1)}\n`);
console.log(`Wrote ${scenarios.length} scenarios to ${out.pathname}`);
