/**
 * Ajout de joueurs pendant la qualification (doc 09, arbitrages de Sim du 14/12/2026).
 *
 * - Possible tant qu'un match du round 1 reste à jouer (règle appliquée aussi par la base).
 * - Nombre libre, tant que personne ne reste exempté au round 1 : avec un exempt, un nombre impair
 *   (le 1er nouveau affronte l'exempté) ; sans exempt, un nombre pair.
 * - Alerte : la suite du tournoi (qualifiés, tableau final, rencontres) est comparée avant / après.
 *   Ce n'est qu'un avertissement : l'admin confirme (arbitrage n° 4).
 */
import { nextPowerOfTwo } from './draw/bracket.ts'
import { groupLayoutLabel, groupLayouts } from './draw/plan.ts'
import { expectedQualifierCount } from './qualification.ts'

export type NextStage = 'preliminary' | 'groups' | 'none'

export type TournamentShape = {
  players: number
  wins: number
  losses: number
  stage: NextStage
  /** Parties à plusieurs : taille et qualifiés par partie. */
  groupSize?: number | null
  groupQualifiers?: number | null
}

export type StageOutlook = {
  qualifiers: number
  /** Joueurs au tableau final et places du tableau (puissance de 2). */
  toBracket: number
  bracketSize: number
  /** Places vides du tableau final (exempts), parties à plusieurs uniquement. */
  bracketByes: number
  /** Parties à plusieurs : qualifiés directs et répartition proposée. */
  directs: number
  layoutLabel: string | null
  /** Rencontres de tout le tournoi (matchs de qualification, parties, matchs du tableau, sans exempts). */
  encounters: number
}

/** Matchs de qualification (exempts exclus) : chaque bilan de n joueurs donne ⌊n/2⌋ matchs. */
export function expectedQualificationMatches(players: number, wins: number, losses: number): number {
  const buckets = new Map<string, number>([['0-0', players]])
  let matches = 0
  for (let played = 0; played < wins + losses - 1; played++) {
    for (let w = Math.min(played, wins - 1); w >= 0; w--) {
      const l = played - w
      if (l >= losses) continue
      const n = buckets.get(`${w}-${l}`) ?? 0
      if (!n) continue
      matches += Math.floor(n / 2)
      if (w + 1 < wins) buckets.set(`${w + 1}-${l}`, (buckets.get(`${w + 1}-${l}`) ?? 0) + Math.ceil(n / 2))
      if (l + 1 < losses) buckets.set(`${w}-${l + 1}`, (buckets.get(`${w}-${l + 1}`) ?? 0) + Math.floor(n / 2))
    }
  }
  return matches
}

/** Suite du tournoi pour un nombre de joueurs donné (répartition proposée pour les parties à plusieurs). */
export function stageOutlook(shape: TournamentShape): StageOutlook {
  const qualifiers = expectedQualifierCount(shape.players, shape.wins, shape.losses)
  const qualificationMatches = expectedQualificationMatches(shape.players, shape.wins, shape.losses)
  if (shape.stage === 'groups') {
    const layout = groupLayouts(qualifiers, shape.groupSize ?? 3, shape.groupQualifiers ?? 2)[0]
    if (layout) {
      return {
        qualifiers,
        toBracket: layout.toBracket,
        bracketSize: nextPowerOfTwo(layout.toBracket),
        bracketByes: layout.byes,
        directs: layout.directs,
        layoutLabel: groupLayoutLabel(layout),
        encounters: qualificationMatches + layout.encounters,
      }
    }
  }
  const toBracket = qualifiers
  return {
    qualifiers,
    toBracket,
    bracketSize: toBracket >= 2 ? nextPowerOfTwo(toBracket) : toBracket,
    bracketByes: 0,
    directs: 0,
    layoutLabel: null,
    encounters: qualificationMatches + Math.max(0, toBracket - 1),
  }
}

export type LateEntryAlert = { level: 'info' | 'warning' | 'strong'; text: string }

/** Format optimisé jusqu'à 32 joueurs au tableau final (doc 08 : 42 joueurs au plus en mini-pong). */
export const OPTIMIZED_BRACKET_SIZE = 32

const plural = (n: number, word: string) => `${n} ${word}${n > 1 ? 's' : ''}`

/** Alertes de l'ajout : ce qui change pour la suite du tournoi, du plus grave au plus léger. */
export function lateEntryAlerts(before: StageOutlook, after: StageOutlook, stage: NextStage): LateEntryAlert[] {
  const alerts: LateEntryAlert[] = []
  if (after.bracketSize > OPTIMIZED_BRACKET_SIZE && before.bracketSize <= OPTIMIZED_BRACKET_SIZE) {
    alerts.push({
      level: 'strong',
      text: `Plus de ${OPTIMIZED_BRACKET_SIZE} joueurs au tableau final (${after.toBracket}) : tableau de ${after.bracketSize}, au-delà du format optimisé.`,
    })
  }
  if (after.bracketSize > before.bracketSize && before.bracketSize >= 2) {
    alerts.push({
      level: 'warning',
      text: `Le tableau final passe de ${before.bracketSize} à ${after.bracketSize} places : un tour de plus.`,
    })
  }
  if (stage === 'groups') {
    if (after.directs > before.directs) {
      alerts.push({
        level: 'warning',
        text: `Qualifiés directs : ${before.directs} → ${after.directs} (tirés au sort parmi les gagnants du round 1).`,
      })
    }
    if (after.bracketByes > before.bracketByes) {
      alerts.push({
        level: 'warning',
        text: `Exempts au 1er tour du tableau : ${before.bracketByes} → ${after.bracketByes}.`,
      })
    }
    if (after.layoutLabel && after.layoutLabel !== before.layoutLabel) {
      alerts.push({ level: 'info', text: `Répartition proposée : ${after.layoutLabel} (au lieu de ${before.layoutLabel ?? 'aucune'}).` })
    }
  }
  if (after.qualifiers !== before.qualifiers) {
    alerts.push({ level: 'info', text: `Qualifiés attendus : ${before.qualifiers} → ${after.qualifiers}.` })
  }
  const extra = after.encounters - before.encounters
  alerts.push({
    level: 'info',
    text: `${extra > 0 ? `+${plural(extra, 'rencontre')}` : 'Pas de rencontre en plus'} sur tout le tournoi (${before.encounters} → ${after.encounters}).`,
  })
  return alerts
}

/** Nombre de joueurs accepté : il ne doit rester personne d'exempté au round 1. */
export function lateEntryCountProblem(count: number, hasBye: boolean): string | null {
  if (count === 0) return null
  if (hasBye && count % 2 === 0) {
    return 'Il y a un exempté au round 1 : ajoute un nombre impair de joueurs (le 1er affrontera l’exempté).'
  }
  if (!hasBye && count % 2 === 1) {
    return 'Pas d’exempté au round 1 : ajoute un nombre pair de joueurs (ils s’affronteront entre eux).'
  }
  return null
}
