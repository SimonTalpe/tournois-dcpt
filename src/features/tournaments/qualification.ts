import { buildGroupStage, buildQualificationFinal, groupLayouts, type DrawResult, type GroupLayout } from '../../lib/draw/plan.ts'
import {
  computeQualification,
  expectedQualifierCount,
  preliminaryByeCount,
  type QualificationStandings,
} from '../../lib/qualification.ts'
import type { Match, Round, TournamentBundle } from './types.ts'

/** Tours de qualification, dans l'ordre. */
export function qualificationRounds(bundle: TournamentBundle): Round[] {
  return bundle.rounds.filter((r) => r.bracket === 'qualification').sort((a, b) => a.round_number - b.round_number)
}

/** Matchs (et exempts) de qualification, round par round. */
export function qualificationMatches(bundle: TournamentBundle): Match[] {
  const order = new Map(qualificationRounds(bundle).map((r) => [r.id, r.round_number]))
  return bundle.matches
    .filter((m) => order.has(m.round_id))
    .sort((a, b) => (order.get(a.round_id) as number) - (order.get(b.round_id) as number) || a.position - b.position)
}

/** Classement de la qualification (null hors de ce format). */
export function qualificationStandings(bundle: TournamentBundle): QualificationStandings | null {
  const { tournament } = bundle
  if (tournament.format !== 'qualification_knockout' || !tournament.qualification_wins || !tournament.qualification_losses) {
    return null
  }
  return computeQualification({
    tournamentId: tournament.id,
    playerIds: bundle.entries.map((e) => e.player_id),
    wins: tournament.qualification_wins,
    losses: tournament.qualification_losses,
    matches: qualificationMatches(bundle).map((m) => ({
      home: m.home_player_id,
      away: m.away_player_id,
      status: m.status,
      winner: m.winner_player_id,
      sets: bundle.sets.get(m.id) ?? [],
      legs: m.home_legs !== null && m.away_legs !== null ? { home: m.home_legs, away: m.away_legs } : null,
    })),
  })
}

/** Qualifiés attendus et exemptés du tour préliminaire (connus dès le lancement). */
export function qualificationOutlook(bundle: TournamentBundle): { qualifiers: number; byes: number } | null {
  const { tournament } = bundle
  if (!tournament.qualification_wins || !tournament.qualification_losses) return null
  const qualifiers = expectedQualifierCount(bundle.entries.length, tournament.qualification_wins, tournament.qualification_losses)
  return {
    qualifiers,
    byes: tournament.qualification_next_stage === 'preliminary' ? preliminaryByeCount(qualifiers) : 0,
  }
}

/** Répartitions possibles en parties à plusieurs (la première est proposée), une fois la qualification terminée. */
export function groupStageLayouts(bundle: TournamentBundle): GroupLayout[] {
  const standings = qualificationStandings(bundle)
  const { tournament } = bundle
  if (!standings?.complete || tournament.qualification_next_stage !== 'groups') return []
  return groupLayouts(standings.qualified.length, tournament.group_size ?? 3, tournament.group_qualifiers ?? 2)
}

/** Phase finale calculée à partir du classement, ou ce qui manque. layoutIndex : répartition choisie (parties). */
export function computeQualificationFinal(
  bundle: TournamentBundle,
  layoutIndex = 0,
): { ok: true; draw: DrawResult } | { ok: false; problems: string[] } {
  const standings = qualificationStandings(bundle)
  if (!standings) return { ok: false, problems: ['Ce tournoi n’a pas de phase de qualification.'] }
  if (!standings.complete) {
    const remaining = standings.rows.filter((r) => r.status === 'playing' || r.status === 'waiting').length
    return { ok: false, problems: [`Qualification en cours : ${remaining} joueur(s) encore en lice.`] }
  }
  if (standings.qualified.length < 2) return { ok: false, problems: ['Il faut au moins 2 qualifiés.'] }
  const stage = bundle.tournament.qualification_next_stage ?? 'preliminary'
  if (stage === 'groups') {
    const layout = groupStageLayouts(bundle)[layoutIndex]
    if (!layout) {
      return { ok: false, problems: ['Pas assez de qualifiés pour des parties à plusieurs : choisis une autre étape.'] }
    }
    const lossesOf = new Map(standings.rows.map((r) => [r.playerId, r.losses]))
    const pairs = new Set(
      qualificationMatches(bundle)
        .filter((m) => m.home_player_id && m.away_player_id)
        .map((m) => [m.home_player_id, m.away_player_id].sort().join('|')),
    )
    return {
      ok: true,
      draw: buildGroupStage(
        standings.qualified.map((playerId) => ({ playerId, losses: lossesOf.get(playerId) ?? 0 })),
        {
          layout,
          perGroup: bundle.tournament.group_qualifiers ?? 2,
          thirdPlace: bundle.tournament.third_place,
          met: (a, b) => pairs.has([a, b].sort().join('|')),
        },
      ),
    }
  }
  return {
    ok: true,
    draw: buildQualificationFinal(standings.qualified, { nextStage: stage, thirdPlace: bundle.tournament.third_place }),
  }
}

/** Partie à plusieurs : joueurs dans l'ordre d'arrivée (si jouée), sinon par nom. */
export function groupRanking(group: { players: { player_id: string; rank: number | null }[] }): string[] {
  return [...group.players].sort((a, b) => (a.rank ?? 99) - (b.rank ?? 99)).map((p) => p.player_id)
}
