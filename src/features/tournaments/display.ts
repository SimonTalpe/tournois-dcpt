import type { BracketKind } from '../../lib/draw/types.ts'
import type { Match, MatchGroup, Round } from './types.ts'

const BRACKET_ORDER: Record<BracketKind, number> = { pool: 0, qualification: 1, group_stage: 2, main: 3, third_place: 4, consolation: 5 }

/** Tours triés : poules, tableau principal, 3e place, consolante. */
export function sortRounds(rounds: readonly Round[]): Round[] {
  return [...rounds].sort(
    (a, b) => BRACKET_ORDER[a.bracket] - BRACKET_ORDER[b.bracket] || a.round_number - b.round_number,
  )
}

/**
 * Numéros des matchs de tableau (« M1 », « M2 »…), dans l'ordre de lecture :
 * tableau principal tour par tour, puis 3e place, puis consolante. Les poules et la qualification ne sont pas numérotées.
 */
export function numberMatches(rounds: readonly Round[], matches: readonly Match[]): Map<string, number> {
  const numbers = new Map<string, number>()
  let next = 1
  for (const round of sortRounds(rounds)) {
    if (round.bracket === 'pool' || round.bracket === 'qualification' || round.bracket === 'group_stage') continue
    const inRound = matches.filter((m) => m.round_id === round.id).sort((a, b) => a.position - b.position)
    for (const match of inRound) numbers.set(match.id, next++)
  }
  return numbers
}

export type SlotSource =
  | { kind: 'winner' | 'loser'; matchId: string }
  /** Qualifié d'une partie à plusieurs (rang 1 = premier). */
  | { kind: 'group'; label: string; rank: number }

/** D'où vient le joueur attendu à chaque place (vainqueur / perdant de tel match, qualifié d'une partie). */
export function slotSources(matches: readonly Match[], groups: readonly MatchGroup[] = []): Map<string, SlotSource> {
  const sources = new Map<string, SlotSource>()
  for (const g of groups) {
    for (const link of g.links) {
      sources.set(`${link.next_match_id}:${link.next_slot}`, { kind: 'group', label: g.label, rank: link.rank })
    }
  }
  for (const m of matches) {
    if (m.next_match_id && m.next_slot) sources.set(`${m.next_match_id}:${m.next_slot}`, { kind: 'winner', matchId: m.id })
    if (m.loser_next_match_id && m.loser_next_slot)
      sources.set(`${m.loser_next_match_id}:${m.loser_next_slot}`, { kind: 'loser', matchId: m.id })
  }
  return sources
}

/**
 * Texte d'attente pour une place encore vide : « Vainqueur M3 », « Perdant M12 ».
 * Match non numéroté (qualification) : describeMatch le désigne par ses joueurs (« Perdant de Léa – Tom »).
 */
export function placeholderLabel(
  source: SlotSource | undefined,
  numbers: Map<string, number>,
  describeMatch?: (matchId: string) => string | null,
): string {
  if (!source) return 'À déterminer'
  if (source.kind === 'group') return `${source.rank === 1 ? '1er' : `${source.rank}e`} partie ${source.label}`
  const n = numbers.get(source.matchId)
  const players = n ? null : (describeMatch?.(source.matchId) ?? null)
  if (players) return `${source.kind === 'winner' ? 'Vainqueur' : 'Perdant'} de ${players}`
  const ref = n ? `M${n}` : 'match précédent'
  return source.kind === 'winner' ? `Vainqueur ${ref}` : `Perdant ${ref}`
}

/** Désigne un match par ses deux joueurs (« Léa – Tom »), pour les textes d'attente hors tableau. */
export function matchPlayersDescriber(
  matches: readonly Pick<Match, 'id' | 'home_player_id' | 'away_player_id'>[],
  nameOf: (playerId: string) => string,
): (matchId: string) => string | null {
  const byId = new Map(matches.map((m) => [m.id, m]))
  return (matchId) => {
    const m = byId.get(matchId)
    return m?.home_player_id && m.away_player_id ? `${nameOf(m.home_player_id)} – ${nameOf(m.away_player_id)}` : null
  }
}

/**
 * Score en manches d'un match de fléchettes joué, affiché seulement s'il y a eu plus d'une manche
 * (une partie unique se lit avec la coche du vainqueur).
 */
export function dartLegsScore(match: Pick<Match, 'status' | 'home_legs' | 'away_legs'>): { home: number; away: number } | null {
  if (match.status !== 'played' || match.home_legs === null || match.away_legs === null) return null
  return match.home_legs + match.away_legs > 1 ? { home: match.home_legs, away: match.away_legs } : null
}

/**
 * Ordre des deux joueurs sur une ligne « A bat B » (liste des matchs de la qualification) :
 * le vainqueur d'abord, sinon l'ordre domicile / extérieur.
 */
export function winnerFirst(
  match: Pick<Match, 'status' | 'home_player_id' | 'away_player_id' | 'winner_player_id'>,
): [string | null, string | null] {
  if (match.status === 'played' && match.winner_player_id && match.winner_player_id === match.away_player_id) {
    return [match.away_player_id, match.home_player_id]
  }
  return [match.home_player_id, match.away_player_id]
}
