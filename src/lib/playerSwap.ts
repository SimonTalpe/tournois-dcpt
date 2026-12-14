/**
 * Échange de deux joueurs au round 1 de la qualification (demande de Sim du 14/12/2026).
 *
 * - Possible pour les joueurs qui n'ont pas encore joué leur premier match : match du round 1 à jouer,
 *   ou exempté du round 1. Pas entre les deux adversaires d'un même match.
 * - Chacun prend la place de l'autre (domicile/extérieur, horaire et lieu restent au match).
 * - Règles appliquées aussi par la base (admin_swap_qualification_players).
 */

export type Round1Match = {
  id: string
  status: string
  home_player_id: string | null
  away_player_id: string | null
}

/** Joueurs du round 1 qui n'ont pas encore joué leur premier match (à jouer ou exempté). */
export function swappablePlayers(round1: Round1Match[]): string[] {
  return round1
    .filter((m) => m.status === 'pending' || m.status === 'bye')
    .flatMap((m) => [m.home_player_id, m.away_player_id])
    .filter((id): id is string => Boolean(id))
}

export type SwapPreview =
  | {
      ok: true
      /** Nouvel adversaire de chacun après l'échange (null : exempté). */
      opponentOfA: string | null
      opponentOfB: string | null
    }
  | { ok: false; problem: string }

function opponentIn(match: Round1Match, player: string): string | null {
  return match.home_player_id === player ? match.away_player_id : match.home_player_id
}

/** Ce que donnerait l'échange de a et b (ou la raison du refus). */
export function swapPreview(round1: Round1Match[], a: string, b: string): SwapPreview {
  if (!a || !b || a === b) return { ok: false, problem: 'Choisis deux joueurs différents.' }
  const open = round1.filter((m) => m.status === 'pending' || m.status === 'bye')
  const matchOf = (p: string) => open.find((m) => m.home_player_id === p || m.away_player_id === p)
  const ma = matchOf(a)
  const mb = matchOf(b)
  if (!ma || !mb)
    return {
      ok: false,
      problem: 'Un des deux joueurs a déjà joué son premier match.',
    }
  if (ma.id === mb.id)
    return {
      ok: false,
      problem: 'Ces deux joueurs s’affrontent déjà : rien à échanger.',
    }
  return {
    ok: true,
    opponentOfA: opponentIn(mb, b),
    opponentOfB: opponentIn(ma, a),
  }
}
