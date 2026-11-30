import type { BracketKind } from '../../lib/draw/types.ts'
import type { SetScore } from '../../lib/scores.ts'

export type Discipline = 'mini_pong' | 'darts'
export type TournamentFormat = 'knockout' | 'pools_knockout' | 'qualification_knockout'
export type QualificationPairing = 'continuous' | 'end_of_round' | 'manual'
export type QualificationNextStage = 'preliminary' | 'groups' | 'none'
export type TournamentStatus = 'draft' | 'in_progress' | 'finished' | 'archived'
export type QualifierPlacement = 'classic' | 'random'
export type MatchStatus = 'pending' | 'bye' | 'played' | 'walkover' | 'cancelled'

export type Tournament = {
  id: string
  name: string
  description: string
  discipline: Discipline
  format: TournamentFormat
  status: TournamentStatus
  pool_count: number | null
  qualifiers_per_pool: number | null
  qualifier_placement: QualifierPlacement
  third_place: boolean
  consolation: boolean
  /** Mini-pong : sets gagnants ; fléchettes : manches gagnantes. */
  default_sets_to_win: number
  default_dart_start: number
  default_dart_double_out: boolean
  /** Format à qualification : victoires pour se qualifier, défaites pour être éliminé, création des rounds. */
  qualification_wins: number | null
  qualification_losses: number | null
  qualification_pairing: QualificationPairing | null
  qualification_next_stage: QualificationNextStage | null
  /** Parties à plusieurs (étape « groups ») : joueurs et qualifiés par partie. */
  group_size: number | null
  group_qualifiers: number | null
  launched_at: string | null
  created_at: string
}

/** Champs modifiables par l'admin (création / configuration). */
export type TournamentInput = Pick<
  Tournament,
  | 'name'
  | 'description'
  | 'discipline'
  | 'format'
  | 'pool_count'
  | 'qualifiers_per_pool'
  | 'qualifier_placement'
  | 'third_place'
  | 'consolation'
  | 'default_sets_to_win'
  | 'default_dart_start'
  | 'default_dart_double_out'
  | 'qualification_wins'
  | 'qualification_losses'
  | 'qualification_pairing'
  | 'qualification_next_stage'
  | 'group_size'
  | 'group_qualifiers'
>

/** Valeurs proposées à la création d'un tournoi. */
export const EMPTY_TOURNAMENT: TournamentInput = {
  name: '',
  description: '',
  discipline: 'mini_pong',
  format: 'knockout',
  pool_count: null,
  qualifiers_per_pool: null,
  qualifier_placement: 'classic',
  third_place: true,
  consolation: false,
  default_sets_to_win: 2,
  default_dart_start: 301,
  default_dart_double_out: false,
  qualification_wins: null,
  qualification_losses: null,
  qualification_pairing: null,
  qualification_next_stage: null,
  group_size: null,
  group_qualifiers: null,
}

/** Réglages proposés quand l'admin choisit le format à qualification (décision du 24/11/2026). */
export function qualificationDefaults(discipline: Discipline): Pick<
  TournamentInput,
  'qualification_wins' | 'qualification_losses' | 'qualification_pairing' | 'qualification_next_stage' | 'group_size' | 'group_qualifiers'
> {
  return {
    qualification_wins: 1,
    qualification_losses: 2,
    qualification_pairing: 'continuous',
    qualification_next_stage: discipline === 'darts' ? 'groups' : 'preliminary',
    group_size: discipline === 'darts' ? 3 : null,
    group_qualifiers: discipline === 'darts' ? 2 : null,
  }
}

export type Player = { id: string; profile_id: string | null; full_name: string }

export type Entry = { tournament_id: string; player_id: string; pool_id: string | null }

export type Pool = { id: string; tournament_id: string; label: string }

export type Round = {
  id: string
  tournament_id: string
  bracket: BracketKind
  round_number: number
  name: string
  /** Mini-pong : sets gagnants ; fléchettes : manches gagnantes. */
  sets_to_win: number
  dart_start: number
  dart_double_out: boolean
}

export type Match = {
  id: string
  tournament_id: string
  round_id: string
  pool_id: string | null
  position: number
  home_player_id: string | null
  away_player_id: string | null
  winner_player_id: string | null
  status: MatchStatus
  next_match_id: string | null
  next_slot: 'home' | 'away' | null
  loser_next_match_id: string | null
  loser_next_slot: 'home' | 'away' | null
  /** Auteur du résultat (profil), saisi par l'admin ?, 1re saisie et dernière modification. */
  result_by: string | null
  result_by_admin: boolean
  result_first_at: string | null
  result_at: string | null
  /** Horaire (instant UTC, saisi en heure de Paris) et lieu. */
  scheduled_at: string | null
  location_id: string | null
  /** Joueur déclaré forfait (statut walkover). */
  forfeit_player_id: string | null
  /** Fléchettes : manches gagnées (match joué uniquement). */
  home_legs: number | null
  away_legs: number | null
}

export type Location = { id: string; name: string }

/** Départage de poule : classement complet d'un groupe de joueurs à égalité. */
export type PoolTiebreak = {
  id: string
  pool_id: string
  player_ids: string[]
  ranking: string[]
  result_by: string | null
  result_by_admin: boolean
  result_first_at: string
  result_at: string
}

/** Tout ce qu'il faut pour afficher un tournoi. */
/** Partie à plusieurs (format à qualification, fléchettes) : 3 ou 4 joueurs, classement complet. */
export type MatchGroup = {
  id: string
  tournament_id: string
  round_id: string
  label: string
  position: number
  qualifiers: number
  status: 'pending' | 'played'
  result_by: string | null
  result_by_admin: boolean
  result_first_at: string | null
  result_at: string | null
  scheduled_at: string | null
  location_id: string | null
  schedule_by: string | null
  /** Joueurs et place à l'arrivée (null tant que la partie n'est pas jouée) ; forfait : classé d'office derrière. */
  players: { player_id: string; rank: number | null; forfeit: boolean }[]
  /** Place au tableau de chaque qualifié. */
  links: { rank: number; next_match_id: string; next_slot: 'home' | 'away' }[]
}

export type TournamentBundle = {
  tournament: Tournament
  entries: Entry[]
  players: Map<string, Player>
  pools: Pool[]
  rounds: Round[]
  matches: Match[]
  /** Scores des sets (mini-pong), par match, dans l'ordre. */
  sets: Map<string, SetScore[]>
  tiebreaks: PoolTiebreak[]
  /** Parties à plusieurs (format à qualification). */
  groups?: MatchGroup[]
  locations: Location[]
  /** Noms des auteurs des résultats (non lisibles par les spectateurs). */
  authors: Map<string, string>
}

export const DISCIPLINE_LABELS: Record<Discipline, string> = {
  mini_pong: 'Mini-pong',
  darts: 'Fléchettes',
}


export const STATUS_LABELS: Record<TournamentStatus, string> = {
  draft: 'Brouillon',
  in_progress: 'En cours',
  finished: 'Terminé',
  archived: 'Archivé',
}

export const FORMAT_LABELS: Record<TournamentFormat, string> = {
  knockout: 'Élimination directe',
  pools_knockout: 'Poules puis élimination directe',
  qualification_knockout: 'Qualification puis élimination directe',
}

export const PAIRING_LABELS: Record<QualificationPairing, string> = {
  continuous: 'Au fil de l’eau',
  end_of_round: 'À la fin de chaque round',
  manual: 'Par l’admin',
}

export const NEXT_STAGE_LABELS: Record<QualificationNextStage, string> = {
  preliminary: 'Tour préliminaire avec exemptions',
  groups: 'Parties à plusieurs',
  none: 'Aucune',
}

/** Format de jeu d'un tour, en clair. */
export function gameFormatLabel(
  discipline: Discipline,
  round: Pick<Round, 'sets_to_win' | 'dart_start'> & Partial<Pick<Round, 'dart_double_out'>>,
): string {
  if (discipline === 'darts') {
    return [
      `${round.dart_start}`,
      round.dart_double_out ? 'sortie double' : null,
      round.sets_to_win > 1 ? `${round.sets_to_win} manches gagnantes` : null,
    ]
      .filter(Boolean)
      .join(' · ')
  }
  return round.sets_to_win === 1 ? '1 set gagnant' : `${round.sets_to_win} sets gagnants`
}
