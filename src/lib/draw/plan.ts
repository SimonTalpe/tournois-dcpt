import { bracketOrder, buildBracket, matchKey, meetingRound, nextPowerOfTwo, type BuiltBracket, type Entrant } from './bracket.ts'
import { buildPoolMatches, drawPools } from './pools.ts'
import { coinFlip, shuffle } from './random.ts'
import type { DrawPlan, PlanGroup, PlanMatch, PlanRound, Rng } from './types.ts'

export type DrawConfig = {
  format: 'knockout' | 'pools_knockout' | 'qualification_knockout'
  poolCount: number | null
  qualifiersPerPool: number | null
  thirdPlace: boolean
  consolation: boolean
  /** Format à qualification : victoires pour se qualifier, défaites pour être éliminé. */
  qualification?: { wins: number; losses: number } | null
}

/** Nombre minimum de joueurs pour le format à qualification (décision du 24/11/2026). */
export const QUALIFICATION_MIN_PLAYERS = 6

export type DrawResult = {
  plan: DrawPlan
  /** Remarques à afficher à l'admin (option non applicable, etc.). */
  notes: string[]
}

/** Vérifie qu'une configuration est jouable avec ce nombre de joueurs. Renvoie un message ou null. */
export function validateDrawConfig(config: DrawConfig, playerCount: number): string | null {
  if (playerCount < 2) return 'Il faut au moins 2 joueurs.'
  if (config.format === 'knockout') return null
  if (config.format === 'qualification_knockout') {
    const { wins, losses } = config.qualification ?? { wins: 0, losses: 0 }
    if (wins < 1 || wins > 3 || losses < 1 || losses > 3) return 'Indique de 1 à 3 victoires pour se qualifier et de 1 à 3 défaites pour être éliminé.'
    if (playerCount < QUALIFICATION_MIN_PLAYERS) return `Il faut au moins ${QUALIFICATION_MIN_PLAYERS} joueurs pour ce format.`
    return null
  }
  const pools = config.poolCount ?? 0
  const qualifiers = config.qualifiersPerPool ?? 0
  if (pools < 1) return 'Indique le nombre de poules.'
  if (pools > 16) return '16 poules au maximum.'
  if (playerCount < pools * 2) return `Avec ${playerCount} joueurs, ${Math.floor(playerCount / 2)} poule(s) au maximum (2 joueurs minimum par poule).`
  const smallestPool = Math.floor(playerCount / pools)
  if (qualifiers < 1) return 'Indique le nombre de qualifiés par poule.'
  if (qualifiers > smallestPool) return `La plus petite poule aura ${smallestPool} joueurs : ${smallestPool} qualifié(s) par poule au maximum.`
  if (qualifiers * pools < 2) return 'Il faut au moins 2 qualifiés au total pour la phase finale.'
  return null
}

/** Tableau principal + options (3e place, consolante) à partir des participants rangés par tête de série. */
export function buildKnockoutPhase(
  mainSeeds: readonly (string | Entrant)[],
  options: { thirdPlace: boolean; consolation: 'first_round_losers' | readonly string[] | null },
  rng: Rng,
): DrawResult & { groupLinks: BuiltBracket['groupLinks'] } {
  const notes: string[] = []
  const main = buildBracket(
    mainSeeds.map((seed) => (typeof seed === 'string' ? ({ kind: 'player', playerId: seed } satisfies Entrant) : seed)),
    'main',
    rng,
  )
  const rounds: PlanRound[] = [...main.rounds]
  const matches: PlanMatch[] = [...main.matches]
  const byKey = new Map(matches.map((m) => [m.key, m]))
  const mainRoundCount = main.rounds.length

  // Match pour la 3e place : perdants des demi-finales.
  if (options.thirdPlace) {
    if (mainSeeds.length < 4) {
      notes.push('Pas de match pour la 3e place : il faut au moins 4 joueurs dans le tableau.')
    } else {
      const thirdKey = matchKey('third_place', 1, 1)
      rounds.push({ key: 'third_place-1', bracket: 'third_place', roundNumber: 1, name: 'Match pour la 3e place' })
      matches.push({
        key: thirdKey,
        roundKey: 'third_place-1',
        poolLabel: null,
        position: 1,
        home: null,
        away: null,
        status: 'pending',
        winner: null,
        next: null,
        loserNext: null,
      })
      const firstSlot = coinFlip(rng) ? 'home' : 'away'
      ;(byKey.get(matchKey('main', mainRoundCount - 1, 1)) as PlanMatch).loserNext = { matchKey: thirdKey, slot: firstSlot }
      ;(byKey.get(matchKey('main', mainRoundCount - 1, 2)) as PlanMatch).loserNext = {
        matchKey: thirdKey,
        slot: firstSlot === 'home' ? 'away' : 'home',
      }
    }
  }

  // Consolante
  if (options.consolation) {
    const semiFinalsFirst =
      options.consolation === 'first_round_losers' && options.thirdPlace && mainRoundCount === 2
    const entrants: Entrant[] = semiFinalsFirst
      ? []
      : options.consolation === 'first_round_losers'
        ? main.matches
            .filter((m) => m.roundKey === 'main-1' && m.status === 'pending')
            .map((m) => ({ kind: 'loser', matchKey: m.key }))
        : options.consolation.map((playerId) => ({ kind: 'player', playerId }))
    if (semiFinalsFirst) {
      notes.push('Pas de consolante : le 1er tour est déjà la demi-finale (les perdants jouent la 3e place).')
    } else if (entrants.length < 2) {
      notes.push('Pas de consolante : il faudrait au moins 2 joueurs à y envoyer.')
    } else {
      const consolation = buildBracket(entrants, 'consolation', rng)
      rounds.push(...consolation.rounds)
      matches.push(...consolation.matches)
      for (const { fromMatchKey, link } of consolation.feederLinks) {
        ;(byKey.get(fromMatchKey) as PlanMatch).loserNext = link
      }
    }
  }

  return { plan: { pools: [], rounds, matches }, notes, groupLinks: main.groupLinks }
}

/**
 * Tirage au lancement du tournoi.
 * - Élimination directe : placement entièrement au sort, exempts répartis dans le tableau.
 * - Poules puis élimination : tirage des poules et calendrier ; la phase finale est générée
 *   par l'admin à la fin des poules (buildFinalPhase).
 */
export function buildLaunchDraw(playerIds: readonly string[], config: DrawConfig, rng: Rng = Math.random): DrawResult {
  const error = validateDrawConfig(config, playerIds.length)
  if (error) throw new Error(error)
  if (new Set(playerIds).size !== playerIds.length) throw new Error('Joueur inscrit en double')

  if (config.format === 'qualification_knockout') {
    const { wins, losses } = config.qualification as { wins: number; losses: number }
    return { plan: buildQualificationLaunch(shuffle(playerIds, rng), wins, losses), notes: [] }
  }

  if (config.format === 'knockout') {
    return buildKnockoutPhase(
      shuffle(playerIds, rng),
      { thirdPlace: config.thirdPlace, consolation: config.consolation ? 'first_round_losers' : null },
      rng,
    )
  }

  const pools = drawPools(playerIds, config.poolCount as number, rng)
  const { round, matches } = buildPoolMatches(pools, rng)
  return { plan: { pools, rounds: [round], matches }, notes: [] }
}

// ---------------------------------------------------------------------------
// Phase finale (format avec poules)
// ---------------------------------------------------------------------------

export type PoolStanding = { label: string; rankedPlayerIds: string[] }

/** Coût d'un placement : deux joueurs d'une même poule qui peuvent se retrouver tôt dans le tableau. */
function samePoolCost(seedPools: readonly string[], size: number, onlyFirstRound = false): number {
  const order = bracketOrder(size)
  const slotOfSeed = new Map(order.map((seed, slot) => [seed, slot]))
  const roundCount = Math.log2(size)
  let cost = 0
  for (let a = 0; a < seedPools.length; a++) {
    for (let b = a + 1; b < seedPools.length; b++) {
      if (seedPools[a] !== seedPools[b]) continue
      const round = meetingRound(slotOfSeed.get(a + 1) as number, slotOfSeed.get(b + 1) as number)
      if (onlyFirstRound) cost += round === 1 ? 1 : 0
      else cost += 4 ** (roundCount - round)
    }
  }
  return cost
}

/**
 * Préférence de présentation à coût égal : au 1er tour, opposer les poules « partenaires »
 * (A↔B, C↔D…), comme dans le croisement habituel 1A–2B, 1B–2A.
 */
function partnerMismatches(seedPools: readonly string[], size: number): number {
  const order = bracketOrder(size)
  let mismatches = 0
  for (let i = 0; i < order.length; i += 2) {
    const a = seedPools[order[i] - 1]
    const b = seedPools[order[i + 1] - 1]
    if (!a || !b) continue
    const partner = String.fromCharCode(((a.charCodeAt(0) - 65) ^ 1) + 65)
    if (b !== partner) mismatches++
  }
  return mismatches
}

function permutations<T>(items: readonly T[]): T[][] {
  if (items.length <= 1) return [[...items]]
  return items.flatMap((item, i) =>
    permutations([...items.slice(0, i), ...items.slice(i + 1)]).map((rest) => [item, ...rest]),
  )
}

/**
 * Ordre des 2es (3es…) de poule ou de partie, à la suite des têtes de série déjà placées : deux joueurs
 * d'une même poule doivent se rencontrer le plus tard possible, puis croisement des poules partenaires.
 * Jusqu'à 7 poules, tous les ordres sont essayés ; au-delà, amélioration par échanges successifs à
 * partir de plusieurs ordres de départ (rotations, inversions), déterministe.
 */
function bestSeedOrder(seedPools: readonly string[], labels: readonly string[], size: number): string[] {
  const cost = (candidate: readonly string[]) => {
    const pools = [...seedPools, ...candidate]
    return samePoolCost(pools, size) * 1000 + partnerMismatches(pools, size)
  }
  if (labels.length <= 7) {
    let best = [...labels]
    let bestCost = Number.POSITIVE_INFINITY
    for (const candidate of permutations(labels)) {
      const c = cost(candidate)
      if (c < bestCost) {
        best = candidate
        bestCost = c
      }
    }
    return best
  }
  const starts: string[][] = []
  for (let shift = 0; shift < labels.length; shift++) {
    const rotated = [...labels.slice(shift), ...labels.slice(0, shift)]
    starts.push(rotated, [...rotated].reverse())
  }
  let best = [...labels]
  let bestCost = Number.POSITIVE_INFINITY
  for (const start of starts) {
    const current = [...start]
    let currentCost = cost(current)
    for (let improved = true; improved; ) {
      improved = false
      for (let i = 0; i < current.length; i++) {
        for (let j = i + 1; j < current.length; j++) {
          ;[current[i], current[j]] = [current[j], current[i]]
          const c = cost(current)
          if (c < currentCost) {
            currentCost = c
            improved = true
          } else {
            ;[current[i], current[j]] = [current[j], current[i]]
          }
        }
      }
    }
    if (currentCost < bestCost) {
      best = [...current]
      bestCost = currentCost
    }
    if (bestCost === 0) break
  }
  return best
}

/**
 * Croisement classique : 1ers de poule en têtes de série (A, B, C…), puis les 2es, 3es…
 * placés pour que deux joueurs d'une même poule se rencontrent le plus tard possible
 * (ex. 2 poules : 1A–2B et 1B–2A, 1A et 2A ne peuvent se retrouver qu'en finale).
 */
export function classicSeeding(standings: readonly PoolStanding[], qualifiersPerPool: number): string[] {
  const total = standings.length * qualifiersPerPool
  const size = nextPowerOfTwo(total)
  const seedPools: string[] = standings.map((s) => s.label)
  const seeds: string[] = standings.map((s) => s.rankedPlayerIds[0])
  for (let rank = 1; rank < qualifiersPerPool; rank++) {
    const best = bestSeedOrder(seedPools, standings.map((s) => s.label), size)
    for (const label of best) {
      seedPools.push(label)
      seeds.push((standings.find((s) => s.label === label) as PoolStanding).rankedPlayerIds[rank])
    }
  }
  return seeds
}

/** Tirage au sort des qualifiés, en évitant si possible deux joueurs d'une même poule au 1er tour. */
export function randomSeeding(standings: readonly PoolStanding[], qualifiersPerPool: number, rng: Rng): string[] {
  const qualified = standings.flatMap((s) =>
    s.rankedPlayerIds.slice(0, qualifiersPerPool).map((playerId) => ({ playerId, pool: s.label })),
  )
  const size = nextPowerOfTwo(qualified.length)
  let best = shuffle(qualified, rng)
  let bestCost = samePoolCost(best.map((q) => q.pool), size, true)
  for (let attempt = 0; attempt < 200 && bestCost > 0; attempt++) {
    const candidate = shuffle(qualified, rng)
    const cost = samePoolCost(candidate.map((q) => q.pool), size, true)
    if (cost < bestCost) {
      best = candidate
      bestCost = cost
    }
  }
  return best.map((q) => q.playerId)
}

/**
 * Phase finale d'un tournoi à poules, à partir des classements de poule (générée par l'admin).
 * Consolante : les non-qualifiés des poules (les mieux classés en tête de série).
 */
export function buildFinalPhase(
  standings: readonly PoolStanding[],
  config: Pick<DrawConfig, 'qualifiersPerPool' | 'thirdPlace' | 'consolation'> & {
    placement: 'classic' | 'random'
  },
  rng: Rng = Math.random,
): DrawResult {
  const q = config.qualifiersPerPool ?? 0
  if (q < 1 || standings.some((s) => s.rankedPlayerIds.length < q)) {
    throw new Error('Classements de poule incomplets')
  }
  if (standings.length * q < 2) throw new Error('Il faut au moins 2 qualifiés')
  const mainSeeds =
    config.placement === 'classic' ? classicSeeding(standings, q) : randomSeeding(standings, q, rng)
  const maxSize = Math.max(...standings.map((s) => s.rankedPlayerIds.length))
  const eliminated: string[] = []
  for (let rank = q; rank < maxSize; rank++) {
    for (const s of standings) if (s.rankedPlayerIds[rank]) eliminated.push(s.rankedPlayerIds[rank])
  }
  return buildKnockoutPhase(
    mainSeeds,
    { thirdPlace: config.thirdPlace, consolation: config.consolation ? eliminated : null },
    rng,
  )
}

// ---------------------------------------------------------------------------
// Format à qualification
// ---------------------------------------------------------------------------

/** Nom d'un round de qualification : « Round 1 », puis « Repêchage » quand 1 victoire suffit. */
export function qualificationRoundName(roundNumber: number, wins: number, losses: number): string {
  if (roundNumber === 1 || wins > 1) return `Round ${roundNumber}`
  return losses > 2 ? `Repêchage ${roundNumber - 1}` : 'Repêchage'
}

/**
 * Lancement : tous les rounds de qualification (V + D − 1 au plus), round 1 tiré au sort
 * (joueurs déjà mélangés, appariés deux à deux ; nombre impair : le dernier est exempt).
 * Les rounds suivants sont créés par la base au fil des résultats.
 */
export function buildQualificationLaunch(shuffledPlayerIds: readonly string[], wins: number, losses: number): DrawPlan {
  const rounds: PlanRound[] = Array.from({ length: wins + losses - 1 }, (_, i) => ({
    key: `qualification-${i + 1}`,
    bracket: 'qualification' as const,
    roundNumber: i + 1,
    name: qualificationRoundName(i + 1, wins, losses),
  }))
  const matches: PlanMatch[] = []
  for (let i = 0; i < shuffledPlayerIds.length; i += 2) {
    const position = i / 2 + 1
    const home = shuffledPlayerIds[i]
    const away = shuffledPlayerIds[i + 1] ?? null
    matches.push({
      key: matchKey('qualification', 1, position),
      roundKey: 'qualification-1',
      poolLabel: null,
      position,
      home,
      away,
      status: away ? 'pending' : 'bye',
      winner: away ? null : home,
      next: null,
      loserNext: null,
    })
  }
  return { pools: [], rounds, matches }
}

/**
 * Phase finale après la qualification, à partir des qualifiés classés (meilleur d'abord).
 * - preliminary : têtes de série dans l'ordre du classement ; les mieux classés sont exemptés
 *   du premier tour, alors appelé « Tour préliminaire ».
 * - none : placement au tirage au sort (exempts répartis comme en élimination directe).
 */
export function buildQualificationFinal(
  rankedQualified: readonly string[],
  config: { nextStage: 'preliminary' | 'groups' | 'none'; thirdPlace: boolean },
  rng: Rng = Math.random,
): DrawResult {
  if (rankedQualified.length < 2) throw new Error('Il faut au moins 2 qualifiés')
  if (config.nextStage === 'groups') throw new Error('Parties à plusieurs : utiliser buildGroupStage')
  const seeds = config.nextStage === 'preliminary' ? [...rankedQualified] : shuffle(rankedQualified, rng)
  const result = buildKnockoutPhase(seeds, { thirdPlace: config.thirdPlace, consolation: null }, rng)
  const size = nextPowerOfTwo(rankedQualified.length)
  if (config.nextStage === 'preliminary' && size !== rankedQualified.length && size > 2) {
    const first = result.plan.rounds.find((r) => r.key === 'main-1') as PlanRound
    first.name = 'Tour préliminaire'
  }
  return result
}

// ---------------------------------------------------------------------------
// Parties à plusieurs (étape « groups » du format à qualification, décisions des 24 et 30/11/2026)
// ---------------------------------------------------------------------------

export type GroupLayout = {
  /** Parties à 3 et à 4 joueurs. */
  threes: number
  fours: number
  /** Qualifiés envoyés directement au tableau final. */
  directs: number
  /** Joueurs au tableau final. */
  toBracket: number
  /** Places vides du tableau (exempts). */
  byes: number
  /** Rencontres de cette étape et du tableau (parties + matchs). */
  encounters: number
}

/**
 * Répartitions possibles des qualifiés en parties de 3 ou 4 (+ quelques qualifiés directs, au plus
 * taille − 1), de la meilleure à la moins bonne : le moins d'exempts au tableau (puissance de 2),
 * puis le moins de qualifiés directs, puis le plus de parties à la taille choisie, puis le moins
 * de rencontres. Ex. 27 qualifiés, parties à 3, 2 qualifiés : 5 parties à 3 + 3 parties à 4 → 16.
 */
export function groupLayouts(qualified: number, groupSize: number, perGroup: number): GroupLayout[] {
  const sizes = [3, 4].filter((size) => size > perGroup)
  const maxDirects = groupSize - 1
  const layouts: GroupLayout[] = []
  for (let threes = 0; threes * 3 <= qualified; threes++) {
    for (let fours = 0; threes * 3 + fours * 4 <= qualified; fours++) {
      if ((threes && !sizes.includes(3)) || (fours && !sizes.includes(4)) || threes + fours === 0) continue
      const directs = qualified - threes * 3 - fours * 4
      if (directs > maxDirects) continue
      const toBracket = (threes + fours) * perGroup + directs
      if (toBracket < 2) continue
      layouts.push({
        threes,
        fours,
        directs,
        toBracket,
        byes: nextPowerOfTwo(toBracket) - toBracket,
        encounters: threes + fours + toBracket - 1,
      })
    }
  }
  const offSize = (l: GroupLayout) => (groupSize === 3 ? l.fours : l.threes)
  return layouts.sort(
    (a, b) => a.byes - b.byes || a.directs - b.directs || offSize(a) - offSize(b) || a.encounters - b.encounters,
  )
}

/** Libellé d'une répartition : « 5 parties à 3 + 3 parties à 4 + 2 qualifiés directs ». */
export function groupLayoutLabel(layout: GroupLayout): string {
  const parts = [
    layout.threes ? `${layout.threes} partie${layout.threes > 1 ? 's' : ''} à 3` : '',
    layout.fours ? `${layout.fours} partie${layout.fours > 1 ? 's' : ''} à 4` : '',
    layout.directs ? `${layout.directs} qualifié${layout.directs > 1 ? 's' : ''} direct${layout.directs > 1 ? 's' : ''}` : '',
  ].filter(Boolean)
  return parts.join(' + ')
}

export type GroupStageQualifier = {
  playerId: string
  /** 0 : gagnant du round 1 (sans défaite) ; sinon repêché. */
  losses: number
}

/**
 * Parties à plusieurs puis tableau final.
 * - Qualifiés directs tirés au sort parmi les joueurs sans défaite (gagnants du round 1).
 * - Composition : les repêchés répartis d'abord (un par partie si possible), complétés par des
 *   gagnants du round 1, au tirage au sort, en évitant les revanches (plusieurs tirages, le meilleur gardé).
 * - Tableau : 1ers de partie en têtes de série, puis les qualifiés directs, puis les 2es (3es…) placés
 *   pour que deux joueurs d'une même partie se rencontrent le plus tard possible (1A–2B, 1B–2A…).
 */
export function buildGroupStage(
  qualifiers: readonly GroupStageQualifier[],
  options: {
    layout: GroupLayout
    perGroup: number
    thirdPlace: boolean
    /** Les deux joueurs se sont déjà affrontés en qualification. */
    met?: (a: string, b: string) => boolean
  },
  rng: Rng = Math.random,
): DrawResult {
  const { layout, perGroup } = options
  const met = options.met ?? (() => false)
  if (layout.threes * 3 + layout.fours * 4 + layout.directs !== qualifiers.length) {
    throw new Error('Répartition incompatible avec le nombre de qualifiés')
  }

  // Qualifiés directs : gagnants du round 1 de préférence.
  const winners = shuffle(qualifiers.filter((q) => q.losses === 0).map((q) => q.playerId), rng)
  const others = shuffle(qualifiers.filter((q) => q.losses > 0).map((q) => q.playerId), rng)
  const directs = [...winners, ...others].slice(0, layout.directs)
  const directSet = new Set(directs)
  const sizes = [...Array(layout.fours).fill(4), ...Array(layout.threes).fill(3)] as number[]

  // Composition : plusieurs tirages, celui qui a le moins de revanches est gardé.
  let best: string[][] = []
  let bestCost = Number.POSITIVE_INFINITY
  for (let attempt = 0; attempt < 200 && bestCost > 0; attempt++) {
    const repechage = shuffle(qualifiers.filter((q) => q.losses > 0 && !directSet.has(q.playerId)).map((q) => q.playerId), rng)
    const firstRound = shuffle(qualifiers.filter((q) => q.losses === 0 && !directSet.has(q.playerId)).map((q) => q.playerId), rng)
    const groups: string[][] = sizes.map(() => [])
    // Un repêché par partie, puis on recommence (parties encore incomplètes seulement).
    let pointer = 0
    for (const id of repechage) {
      for (let k = 0; k < groups.length; k++) {
        const index = (pointer + k) % groups.length
        if (groups[index].length < sizes[index]) {
          groups[index].push(id)
          pointer = index + 1
          break
        }
      }
    }
    for (const id of firstRound) {
      const target = groups.findIndex((members, i) => members.length < sizes[i])
      groups[target].push(id)
    }
    // Ordre des parties au hasard (les parties à 4 ne sont pas toutes en tête).
    const shuffled = shuffle(groups, rng)
    let cost = 0
    for (const members of shuffled) {
      for (let a = 0; a < members.length; a++) for (let b = a + 1; b < members.length; b++) if (met(members[a], members[b])) cost++
    }
    if (cost < bestCost) {
      best = shuffled
      bestCost = cost
    }
  }

  const planGroups: PlanGroup[] = best.map((playerIds, i) => ({
    key: `group-${i + 1}`,
    label: String.fromCharCode(65 + i),
    position: i + 1,
    qualifiers: perGroup,
    playerIds,
    links: [],
  }))

  // Têtes de série : 1ers, qualifiés directs, puis 2es, 3es… placés au mieux.
  const total = layout.toBracket
  const size = nextPowerOfTwo(total)
  const seedPools: string[] = planGroups.map((group) => group.label)
  const seeds: Entrant[] = planGroups.map((group) => ({ kind: 'group', groupKey: group.key, rank: 1 }))
  directs.forEach((playerId, i) => {
    seedPools.push(`direct-${i}`)
    seeds.push({ kind: 'player', playerId })
  })
  for (let rank = 2; rank <= perGroup; rank++) {
    const order = bestSeedOrder(seedPools, planGroups.map((group) => group.label), size)
    for (const label of order) {
      const group = planGroups.find((pg) => pg.label === label) as PlanGroup
      seedPools.push(label)
      seeds.push({ kind: 'group', groupKey: group.key, rank })
    }
  }

  const knockout = buildKnockoutPhase(seeds, { thirdPlace: options.thirdPlace, consolation: null }, rng)
  for (const { groupKey, rank, link } of knockout.groupLinks) {
    ;(planGroups.find((pg) => pg.key === groupKey) as PlanGroup).links.push({ rank, ...link })
  }
  for (const group of planGroups) group.links.sort((a, b) => a.rank - b.rank)
  return { plan: { ...knockout.plan, groups: planGroups }, notes: knockout.notes }
}
