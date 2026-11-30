import { describe, expect, it } from 'vitest'
import { buildGroupStage, groupLayouts, type GroupLayout } from './draw/plan.ts'
import { seededRng } from './draw/random.ts'
import type { DrawPlan } from './draw/types.ts'

/**
 * Campagne de tests des parties à plusieurs (30/11/2026) : propriétés vérifiées sur toutes les tailles
 * de 2 à 64 qualifiés, parties à 3 ou à 4, tous les nombres de qualifiés par partie.
 */

const nextPowerOfTwo = (n: number) => 2 ** Math.ceil(Math.log2(Math.max(n, 1)))

/** Tour (1 = premier tour) où deux places du tableau peuvent au plus tôt se rencontrer. */
function meetingRound(plan: DrawPlan, a: string, b: string): number {
  const byKey = new Map(plan.matches.map((m) => [m.key, m]))
  const path = (key: string) => {
    const keys: string[] = []
    for (let current = byKey.get(key); current; current = current.next ? byKey.get(current.next.matchKey) : undefined) {
      keys.push(current.key)
    }
    return keys
  }
  const pa = path(a)
  const pb = new Set(path(b))
  const common = pa.find((k) => pb.has(k)) as string
  const round = plan.rounds.find((r) => r.key === byKey.get(common)?.roundKey)
  return round?.roundNumber ?? 0
}

function qualifiersFor(n: number, rng: () => number) {
  return Array.from({ length: n }, (_, i) => ({ playerId: `q${i + 1}`, losses: rng() < 0.6 ? 0 : 1 }))
}

const configs: { size: number; per: number }[] = [
  { size: 3, per: 1 },
  { size: 3, per: 2 },
  { size: 4, per: 1 },
  { size: 4, per: 2 },
  { size: 4, per: 3 },
]

describe('répartitions en parties (2 à 64 qualifiés)', () => {
  for (const { size, per } of configs) {
    it(`parties à ${size}, ${per} qualifié(s) par partie`, () => {
      for (let n = 2; n <= 64; n++) {
        const layouts = groupLayouts(n, size, per)
        for (const l of layouts) {
          expect(l.threes * 3 + l.fours * 4 + l.directs).toBe(n)
          expect(l.directs).toBeLessThanOrEqual(size - 1)
          expect(l.threes + l.fours).toBeGreaterThan(0)
          expect(l.toBracket).toBe((l.threes + l.fours) * per + l.directs)
          expect(l.toBracket).toBeGreaterThanOrEqual(2)
          expect(l.byes).toBe(nextPowerOfTwo(l.toBracket) - l.toBracket)
          // Une partie qualifie moins de joueurs qu'elle n'en compte.
          if (per >= 3) expect(l.threes).toBe(0)
        }
        // Pas de doublon ; la première proposition a le moins d'exempts possible.
        expect(new Set(layouts.map((l) => `${l.threes}-${l.fours}`)).size).toBe(layouts.length)
        if (layouts.length) expect(layouts[0].byes).toBe(Math.min(...layouts.map((l) => l.byes)))
        // Dès 3 qualifiés (4 pour des parties à 4 qualifiant 3), une répartition existe.
        if (n >= (per === 2 ? 3 : 4) && per < size) expect(layouts.length, `${n} qualifiés`).toBeGreaterThan(0)
      }
    })
  }

  it('tailles des tournois de décembre : 33 joueurs mini-pong n/a, 36 fléchettes → 27 qualifiés', () => {
    expect(groupLayouts(27, 3, 2)[0]).toMatchObject({ threes: 5, fours: 3, directs: 0, toBracket: 16, byes: 0 })
    // Parties à 4, 2 qualifiés : 27 = 6×4 + 3 directs → 15 au tableau (1 exempt) ou mieux.
    const four = groupLayouts(27, 4, 2)[0]
    expect(four.toBracket + four.byes).toBe(16)
  })
})

describe('composition des parties et tableau (toutes tailles, plusieurs tirages)', () => {
  for (const { size, per } of configs) {
    it(`parties à ${size}, ${per} qualifié(s) par partie`, () => {
      const rng = seededRng(size * 10 + per)
      let lateMeetings = 0
      let pairs = 0
      for (let n = 3; n <= 48; n++) {
        const layouts = groupLayouts(n, size, per).slice(0, 3)
        for (const layout of layouts) {
          for (let draw = 0; draw < 3; draw++) {
            const qualifiers = qualifiersFor(n, rng)
            const label = `${n} qualifiés, ${describeLayout(layout)}, tirage ${draw}`
            const { plan } = buildGroupStage(qualifiers, { layout, perGroup: per, thirdPlace: draw === 1 }, rng)
            const groups = plan.groups ?? []

            // Chaque qualifié une seule fois : dans une partie ou au tableau directement.
            const inGroups = groups.flatMap((g) => g.playerIds)
            const firstRoundKey = plan.rounds.find((r) => r.bracket === 'main' && r.roundNumber === 1)?.key
            const firstRound = plan.matches.filter((m) => m.roundKey === firstRoundKey)
            const directs = firstRound.flatMap((m) => [m.home, m.away]).filter((x): x is string => Boolean(x))
            expect([...inGroups, ...directs].sort(), label).toEqual(qualifiers.map((q) => q.playerId).sort())
            expect(directs, label).toHaveLength(layout.directs)

            // Tailles des parties, libellés A, B, C…
            expect(groups.filter((g) => g.playerIds.length === 3), label).toHaveLength(layout.threes)
            expect(groups.filter((g) => g.playerIds.length === 4), label).toHaveLength(layout.fours)
            expect(groups.map((g) => g.label).join(''), label).toBe(
              groups.map((_, i) => String.fromCharCode(65 + i)).join(''),
            )

            // Qualifiés directs : gagnants du round 1 tant qu'il y en a.
            const winners = qualifiers.filter((q) => q.losses === 0).map((q) => q.playerId)
            const directWinners = directs.filter((id) => winners.includes(id)).length
            expect(directWinners, label).toBe(Math.min(layout.directs, winners.length))

            // Repêchés répartis : écart d'au plus 1 entre les parties (dans la limite de leur taille).
            const repeches = new Set(qualifiers.filter((q) => q.losses > 0).map((q) => q.playerId))
            const perGroupRepeches = groups.map((g) => g.playerIds.filter((id) => repeches.has(id)).length)
            const spread = Math.max(...perGroupRepeches) - Math.min(...perGroupRepeches)
            const full = groups.some((g, i) => perGroupRepeches[i] === g.playerIds.length)
            if (!full) expect(spread, `${label} : repêchés ${perGroupRepeches.join('/')}`).toBeLessThanOrEqual(1)

            // Liens : un par qualifié (rangs 1..per), places toutes différentes et libres au départ.
            const slots = new Set<string>()
            for (const g of groups) {
              expect(g.links.map((l) => l.rank), label).toEqual(Array.from({ length: per }, (_, i) => i + 1))
              for (const l of g.links) {
                const key = `${l.matchKey}:${l.slot}`
                expect(slots.has(key), `${label} : place ${key} en double`).toBe(false)
                slots.add(key)
                const match = plan.matches.find((m) => m.key === l.matchKey)
                expect(match, label).toBeDefined()
                expect(match?.[l.slot], `${label} : place ${key} déjà occupée`).toBeNull()
              }
            }
            expect(slots.size + directs.length, label).toBe(layout.toBracket)

            // Tableau : puissance de 2, exempts = places vides.
            expect(firstRound.length * 2, label).toBe(nextPowerOfTwo(layout.toBracket))
            const byes = firstRound.filter((m) => m.status === 'bye').length
            expect(byes, label).toBe(layout.byes)

            // Deux qualifiés d'une même partie : jamais au 1er tour s'il y a au moins 2 parties.
            if (groups.length >= 2) {
              for (const g of groups) {
                const keys = g.links.map((l) => l.matchKey)
                expect(new Set(keys).size, `${label} : partie ${g.label} se retrouve au 1er tour`).toBe(keys.length)
              }
            }
            // 1er et 2e d'une même partie : le plus tard possible (finale) pour 2 qualifiés par partie.
            if (per === 2 && groups.length >= 2 && layout.directs === 0 && layout.byes === 0) {
              const rounds = plan.rounds.filter((r) => r.bracket === 'main').length
              for (const g of groups) {
                pairs++
                if (meetingRound(plan, g.links[0].matchKey, g.links[1].matchKey) === rounds) lateMeetings++
              }
            }
          }
        }
      }
      if (per === 2 && pairs) {
        // Tableau complet sans qualifié direct : tous les 1er/2e d'une même partie en moitiés opposées.
        expect(lateMeetings, `${lateMeetings}/${pairs} paires séparées jusqu'à la finale`).toBe(pairs)
      }
    }, 60_000)
  }
})

describe('cas du tournoi de fléchettes de décembre (36 joueurs → 27 qualifiés)', () => {
  it('200 tirages : 8 parties (5 à 3, 3 à 4), 16 au tableau, aucune paire d’une même partie avant la finale', () => {
    const rng = seededRng(36)
    const layout = groupLayouts(27, 3, 2)[0]
    for (let draw = 0; draw < 200; draw++) {
      // Après 1 victoire / 2 défaites à 36 : 18 gagnants du round 1 + 9 repêchés.
      const qualifiers = Array.from({ length: 27 }, (_, i) => ({ playerId: `j${i + 1}`, losses: i < 18 ? 0 : 1 }))
      const { plan } = buildGroupStage(qualifiers, { layout, perGroup: 2, thirdPlace: true }, rng)
      const groups = plan.groups ?? []
      expect(groups).toHaveLength(8)
      // 9 repêchés pour 8 parties : chaque partie en a au moins un.
      for (const g of groups) expect(g.playerIds.some((id) => Number(id.slice(1)) > 18)).toBe(true)
      for (const g of groups) expect(meetingRound(plan, g.links[0].matchKey, g.links[1].matchKey)).toBe(4)
    }
  }, 60_000)

  it('un tirage reste rapide, même à 64 qualifiés', () => {
    for (const [n, size, per] of [[27, 3, 2], [64, 3, 2], [64, 4, 3], [48, 4, 2]]) {
      const layout = groupLayouts(n, size, per)[0]
      const qualifiers = Array.from({ length: n }, (_, i) => ({ playerId: `j${i + 1}`, losses: i % 3 ? 0 : 1 }))
      const start = performance.now()
      buildGroupStage(qualifiers, { layout, perGroup: per, thirdPlace: false }, seededRng(n))
      expect(performance.now() - start, `${n} qualifiés`).toBeLessThan(1500)
    }
  })
})

function describeLayout(l: GroupLayout): string {
  return `${l.threes}×3 + ${l.fours}×4 + ${l.directs} directs`
}
