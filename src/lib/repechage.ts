/**
 * Repêchage tiré pendant le round 1 de la qualification (demande de Sim du 15/12/2026).
 *
 * - Réglages 1 victoire / 2 défaites, création des matchs « à la fin du round » ou « par l'admin »
 *   (pas « au fil de l'eau », où les perdants sont appariés dès qu'ils sont libres).
 * - Possible tant que le repêchage n'a aucun match : chaque match du round 1 reçoit une case
 *   « perdant de ce match » (tirage au sort par la base, admin_draw_qualification_repechage).
 *   Nombre impair de matchs : une case exempte (le perdant qui y arrive est qualifié d'office).
 */
type Pairing = 'continuous' | 'end_of_round' | 'manual'

export type RepechageInputMatch = {
  /** Numéro du round de qualification (1 = round 1, 2 = repêchage). */
  round: number
  status: 'pending' | 'bye' | 'played' | 'walkover' | 'cancelled'
  loserNextMatchId: string | null
}

export type RepechageDrawState =
  /** Format, réglages ou mode de création non concernés, ou repêchage déjà commencé sans tirage. */
  | { kind: 'hidden' }
  | { kind: 'drawn' }
  /** Matchs du repêchage à créer, case exempte, perdants déjà connus (matchs du round 1 joués). */
  | { kind: 'available'; matches: number; bye: boolean; losersKnown: number }

/** Repêchage tiré d'avance : un match du round 1 envoie déjà son perdant au repêchage. */
export function isRepechageDrawn(matches: readonly RepechageInputMatch[]): boolean {
  return matches.some((m) => m.round === 1 && m.loserNextMatchId !== null)
}

export function repechageDrawState(input: {
  wins: number | null
  losses: number | null
  pairing: Pairing | null
  matches: readonly RepechageInputMatch[]
}): RepechageDrawState {
  if (input.wins !== 1 || input.losses !== 2) return { kind: 'hidden' }
  if (isRepechageDrawn(input.matches)) return { kind: 'drawn' }
  if (input.pairing === 'continuous' || input.pairing === null) return { kind: 'hidden' }
  if (input.matches.some((m) => m.round >= 2)) return { kind: 'hidden' }
  const real = input.matches.filter((m) => m.round === 1 && ['pending', 'played', 'walkover'].includes(m.status))
  if (real.length === 0) return { kind: 'hidden' }
  return {
    kind: 'available',
    matches: Math.ceil(real.length / 2),
    bye: real.length % 2 === 1,
    losersKnown: real.filter((m) => m.status === 'played' || m.status === 'walkover').length,
  }
}
