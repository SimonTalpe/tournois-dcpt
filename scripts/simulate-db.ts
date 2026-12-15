/**
 * Simulation de bout en bout : des tournois complets joués dans une vraie base PostgreSQL
 * (migrations Supabase appliquées), avec la logique du site (tirage, classements, phase finale).
 *
 * Pour chaque tournoi (configuration aléatoire) :
 *   lancement → saisie de tous les résultats par les joueurs ou l'admin (corrections, effacements,
 *   inversions domicile/extérieur, lieux/horaires au passage) → classements et départages →
 *   phase finale → fin du tournoi, avec vérification des invariants après chaque action.
 *
 * Usage : node scripts/simulate-db.ts <nom_de_la_base> [nombre_de_tournois] [graine]
 * (connexion via PGHOST, PGPORT, PGUSER, PGPASSWORD)
 */
import { randomUUID } from 'node:crypto'
import pg from 'pg'
import { buildLaunchDraw, type DrawConfig } from '../src/lib/draw/plan.ts'
import { poolStandings, computeFinalPhase } from '../src/features/tournaments/standings.ts'
import { computeQualificationFinal, groupStageLayouts, qualificationStandings } from '../src/features/tournaments/qualification.ts'
import { expectedQualifierCount } from '../src/lib/qualification.ts'
import { timeSlots } from '../src/lib/schedule.ts'
import type { Match, TournamentBundle, Tournament } from '../src/features/tournaments/types.ts'
import { replayElo, type EloEvent } from '../src/features/ranking/elo.ts'

const [, , database, countArg = '60', seedArg = String(Date.now() % 100000)] = process.argv
if (!database) throw new Error('Nom de la base manquant')
const TOURNAMENTS = Number(countArg)
let seed = Number(seedArg)
/** Générateur pseudo-aléatoire reproductible (mulberry32). */
function rng(): number {
  seed |= 0
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}
const pick = <T>(items: readonly T[]): T => items[Math.floor(rng() * items.length)]
const chance = (p: number) => rng() < p

const client = new pg.Client({ database })
await client.connect()

const ADMIN = '00000000-0000-0000-0000-00000000000a'
const stats = {
  tournaments: 0,
  matches: 0,
  byPlayer: 0,
  byAdmin: 0,
  corrections: 0,
  clears: 0,
  swaps: 0,
  schedules: 0,
  tiebreaks: 0,
  finalPhases: 0,
  finalPhaseResets: 0,
  qualificationTournaments: 0,
  qualificationByes: 0,
  qualificationRoundsByAdmin: 0,
  qualificationByeSwaps: 0,
  qualificationLateEntries: 0,
  qualificationLatePlayers: 0,
  qualificationLateByesCancelled: 0,
  qualificationPlayerSwaps: 0,
  qualificationPlayerSwapsWithBye: 0,
  qualificationPlayerSwapRefusals: 0,
  qualificationRepechageDraws: 0,
  qualificationRepechageRefusals: 0,
  groupStages: 0,
  groupsPlayed: 0,
  groupsByCounter: 0,
  groupCorrections: 0,
  groupClears: 0,
  groupReplacements: 0,
  groupRefusals: 0,
  groupForfeits: 0,
  bigTournaments: 0,
  refusals: 0,
  replacements: 0,
  walkovers: 0,
  walkoversAwaitingOpponent: 0,
  cancellations: 0,
  reopenings: 0,
  playerForfeits: 0,
  dartMatchesByCounter: 0,
  dartTiebreaksByCounter: 0,
  rankedMatches: 0,
  rankedCorrections: 0,
  rankedDeletions: 0,
  rankedLimitRefusals: 0,
  eloRows: 0,
  eloMerges: 0,
}

class Failure extends Error {}
function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Failure(message)
}

/** Exécute une requête en tant qu'utilisateur (droits et règles de sécurité appliqués), dans une transaction. */
async function as<T = unknown>(userId: string, sql: string, params: unknown[] = []): Promise<T[]> {
  await client.query('begin')
  try {
    await client.query(`select set_config('request.jwt.claim.sub', $1, true)`, [userId])
    await client.query('set local role authenticated')
    const result = await client.query(sql, params)
    await client.query('commit')
    return result.rows as T[]
  } catch (e) {
    await client.query('rollback')
    ;(e as Error).message += ` [${sql.trim().split('\n')[0].slice(0, 60)}]`
    throw e
  }
}
/** Superutilisateur (mise en place et lectures de contrôle). */
async function su<T = unknown>(sql: string, params: unknown[] = []): Promise<T[]> {
  return (await client.query(sql, params)).rows as T[]
}

// ---------------------------------------------------------------- Comptes
const accounts: string[] = []
await su(
  `insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values ($1, 'sim@fft.fr', '{"full_name":"Sim Admin"}', now())`,
  [ADMIN],
)
await su(`update public.profiles set role = 'admin' where id = $1`, [ADMIN])
for (let i = 1; i <= 20; i++) {
  const id = `00000000-0000-0000-0001-${String(i).padStart(12, '0')}`
  await su(
    `insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values ($1, $2, jsonb_build_object('full_name', $3::text), now())`,
    [id, `joueur${i}@fft.fr`, `Joueur ${i}`],
  )
  accounts.push(id)
}
const accountPlayer = new Map<string, string>() // profil → participant
for (const profileId of accounts) {
  const [row] = await as<{ id: string }>(
    ADMIN,
    `insert into public.players (profile_id, full_name) values ($1, '--') returning id`,
    [profileId],
  )
  accountPlayer.set(profileId, row.id)
}
const profileOfPlayer = new Map([...accountPlayer].map(([profile, player]) => [player, profile]))
const [{ id: locationId }] = await su<{ id: string }>(`select id from public.locations order by name limit 1`)

// ---------------------------------------------------------------- Lecture d'un tournoi (forme utilisée par le site)
async function loadBundle(tournamentId: string): Promise<TournamentBundle> {
  const [tournament] = await su<Tournament>(`select * from public.tournaments where id = $1`, [tournamentId])
  const entries = await su<TournamentBundle['entries'][number]>(
    `select tournament_id, player_id, pool_id from public.tournament_entries where tournament_id = $1`,
    [tournamentId],
  )
  const pools = await su<TournamentBundle['pools'][number]>(
    `select id, tournament_id, label from public.pools where tournament_id = $1 order by label`,
    [tournamentId],
  )
  const rounds = await su<TournamentBundle['rounds'][number]>(
    `select id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, dart_double_out from public.tournament_rounds where tournament_id = $1`,
    [tournamentId],
  )
  const matches = await su<Match>(
    `select id, tournament_id, round_id, pool_id, position, home_player_id, away_player_id, winner_player_id, status,
            next_match_id, next_slot, loser_next_match_id, loser_next_slot, result_by, result_by_admin,
            result_first_at::text, result_at::text, scheduled_at::text, location_id, home_legs, away_legs
     from public.matches where tournament_id = $1 order by position`,
    [tournamentId],
  )
  const setRows = await su<{ match_id: string; home_points: number; away_points: number }>(
    `select s.match_id, s.home_points, s.away_points from public.match_sets s
     join public.matches m on m.id = s.match_id where m.tournament_id = $1 order by s.match_id, s.set_number`,
    [tournamentId],
  )
  const sets = new Map<string, { home: number; away: number }[]>()
  for (const s of setRows) sets.set(s.match_id, [...(sets.get(s.match_id) ?? []), { home: s.home_points, away: s.away_points }])
  const tiebreaks = await su<TournamentBundle['tiebreaks'][number]>(
    `select t.id, t.pool_id, t.player_ids, t.ranking, t.result_by, t.result_by_admin, t.result_first_at::text, t.result_at::text
     from public.pool_tiebreaks t join public.pools p on p.id = t.pool_id where p.tournament_id = $1`,
    [tournamentId],
  )
  const players = await su<{ id: string; profile_id: string | null; full_name: string }>(`select * from public.players`)
  const groups = await su<NonNullable<TournamentBundle['groups']>[number]>(
    `select g.id, g.tournament_id, g.round_id, g.label, g.position, g.qualifiers, g.status, g.result_by, g.result_by_admin,
            g.result_first_at::text, g.result_at::text, g.scheduled_at::text, g.location_id, g.schedule_by,
            (select coalesce(json_agg(json_build_object('player_id', gp.player_id, 'rank', gp.rank, 'forfeit', gp.forfeit)), '[]')
             from public.match_group_players gp where gp.group_id = g.id) as players,
            (select coalesce(json_agg(json_build_object('rank', l.rank, 'next_match_id', l.next_match_id, 'next_slot', l.next_slot)), '[]')
             from public.match_group_links l where l.group_id = g.id) as links
     from public.match_groups g where g.tournament_id = $1 order by g.position`,
    [tournamentId],
  )
  return {
    groups,
    tournament,
    entries,
    players: new Map(players.map((p) => [p.id, p])),
    pools,
    rounds,
    matches,
    sets,
    tiebreaks,
    locations: [],
    authors: new Map(),
  }
}

// ---------------------------------------------------------------- Résultats aléatoires valides
function randomSets(setsToWin: number, winnerIsHome: boolean): { home: number; away: number }[] {
  const sets: { home: number; away: number }[] = []
  let won = 0
  let lost = 0
  while (won < setsToWin) {
    const winnerTakesSet = lost === setsToWin - 1 ? true : chance(0.65)
    const loserPoints = Math.floor(rng() * 10)
    const extended = chance(0.15)
    const [w, l] = extended ? [12 + Math.floor(rng() * 4), 0] : [11, loserPoints]
    const score = extended ? [w, w - 2] : [w, l]
    const [a, b] = winnerTakesSet ? score : [score[1], score[0]]
    sets.push(winnerIsHome ? { home: a, away: b } : { home: b, away: a })
    if (winnerTakesSet) won++
    else lost++
  }
  return sets
}

/** Profil autorisé à saisir pour ce match : un des joueurs (compte) ou l'admin. */
function actorFor(match: Match): string {
  const candidates = [match.home_player_id, match.away_player_id]
    .map((p) => (p ? profileOfPlayer.get(p) : undefined))
    .filter((p): p is string => Boolean(p))
  return candidates.length && chance(0.7) ? pick(candidates) : ADMIN
}

/** Score en manches (fléchettes) : le vainqueur a toutes les manches requises, le perdant moins. */
function randomLegs(legsToWin: number, winnerIsHome: boolean): { home: number; away: number } {
  const loser = Math.floor(rng() * legsToWin)
  return winnerIsHome ? { home: legsToWin, away: loser } : { home: loser, away: legsToWin }
}

async function submit(actor: string, match: Match, discipline: string, setsToWin: number, winnerIsHome: boolean) {
  const winner = winnerIsHome ? match.home_player_id : match.away_player_id
  if (discipline === 'darts') {
    // Une fois sur cinq en manche unique : ancienne saisie « vainqueur seul » (site en cache).
    if (setsToWin === 1 && chance(0.2)) await as(actor, `select public.submit_match_result($1, $2, null)`, [match.id, winner])
    else {
      await as(actor, `select public.submit_match_result($1, null, $2::jsonb)`, [
        match.id,
        JSON.stringify(randomLegs(setsToWin, winnerIsHome)),
      ])
    }
  } else {
    await as(actor, `select public.submit_match_result($1, null, $2::jsonb)`, [
      match.id,
      JSON.stringify(randomSets(setsToWin, winnerIsHome)),
    ])
  }
}

type LegPlayer = { player_id: string; rank: number; remaining: number; darts: number; points: number }

/** Résultat d'une partie jouée au compteur entre plusieurs joueurs, classés dans l'ordre `ranking`. */
function dartPlayers(order: string[], ranking: string[], start: number): LegPlayer[] {
  return order.map((id) => {
    const rank = ranking.indexOf(id) + 1
    const finished = rank < ranking.length || ranking.length === 1
    const remaining = finished ? 0 : 2 + Math.floor(rng() * (start - 2))
    return { player_id: id, rank, remaining, darts: 9 + Math.floor(rng() * 30), points: start - remaining }
  })
}

/** Match joué au compteur : manches alternant le joueur qui commence, dernière manche au vainqueur. */
async function submitByCounter(actor: string, match: Match, round: { sets_to_win: number; dart_start: number }, winnerIsHome: boolean) {
  const home = match.home_player_id as string
  const away = match.away_player_id as string
  const [winner, loser] = winnerIsHome ? [home, away] : [away, home]
  const loserLegs = Math.floor(rng() * round.sets_to_win)
  const order = [...Array(round.sets_to_win - 1).fill(winner), ...Array(loserLegs).fill(loser)].sort(() => rng() - 0.5)
  order.push(winner)
  const legs = order.map((legWinner, i) => ({
    game_id: randomUUID(),
    started_at: new Date(Date.now() - 60_000).toISOString(),
    players: dartPlayers(i % 2 === 0 ? [home, away] : [away, home], [legWinner, legWinner === home ? away : home], round.dart_start),
  }))
  await as(actor, `select public.record_dart_match($1, $2::jsonb)`, [match.id, JSON.stringify(legs)])
  // Nouvel essai (coupure réseau) : sans effet.
  if (chance(0.1)) await as(actor, `select public.record_dart_match($1, $2::jsonb)`, [match.id, JSON.stringify(legs)])
  const games = await su<{ leg_number: number; start_score: number; double_out: boolean }>(
    `select leg_number, start_score, double_out from public.dart_games where match_id = $1 order by leg_number`,
    [match.id],
  )
  const [r] = await su<{ dart_double_out: boolean }>(`select dart_double_out from public.tournament_rounds where id = $1`, [
    match.round_id,
  ])
  assert(
    games.length === legs.length && games.every((g, i) => g.leg_number === i + 1 && g.start_score === round.dart_start && g.double_out === r.dart_double_out),
    'compteur : manches mal enregistrées',
  )
  const [m] = await su<Match & { home_legs: number; away_legs: number }>(`select * from public.matches where id = $1`, [match.id])
  const expected = winnerIsHome ? [round.sets_to_win, loserLegs] : [loserLegs, round.sets_to_win]
  assert(m.home_legs === expected[0] && m.away_legs === expected[1], 'compteur : score en manches incorrect')
  return legs
}

/** Vérifie l'avancement d'un match joué : vainqueur et perdant à leur place (exempts de consolante compris). */
async function checkAdvancement(matchId: string) {
  const [m] = await su<Match & { forfeit_player_id: string | null }>(`select * from public.matches where id = $1`, [matchId])
  assert((m.status === 'played' || m.status === 'walkover') && m.winner_player_id, `match ${matchId} sans vainqueur`)
  assert([m.home_player_id, m.away_player_id].includes(m.winner_player_id), 'vainqueur hors du match')
  const loser = m.winner_player_id === m.home_player_id ? m.away_player_id : m.home_player_id
  if (m.status === 'walkover') assert(m.forfeit_player_id === loser, 'forfait : le perdant n’est pas le joueur forfait')
  for (const [target, slot, player] of [
    [m.next_match_id, m.next_slot, m.winner_player_id],
    [m.loser_next_match_id, m.loser_next_slot, loser],
  ] as const) {
    if (!target) continue
    const [t] = await su<Match>(`select * from public.matches where id = $1`, [target])
    assert(t[`${slot}_player_id` as 'home_player_id'] === player, `avancement incorrect vers ${t.plan_key ?? target}`)
    if (t.status === 'bye' || t.status === 'walkover') {
      assert(t.winner_player_id === player, `${t.status} : joueur arrivé non qualifié d’office`)
      if (t.next_match_id) {
        const [n] = await su<Match>(`select * from public.matches where id = $1`, [t.next_match_id])
        assert(n[`${t.next_slot}_player_id` as 'home_player_id'] === player, 'exempt de consolante : joueur non avancé')
      }
    }
  }
  // Les sets enregistrés désignent bien le vainqueur.
  const sets = await su<{ home_points: number; away_points: number }>(
    `select home_points, away_points from public.match_sets where match_id = $1 order by set_number`,
    [matchId],
  )
  if (sets.length) {
    const home = sets.filter((s) => s.home_points > s.away_points).length
    const away = sets.length - home
    assert((home > away) === (m.winner_player_id === m.home_player_id), 'sets incohérents avec le vainqueur')
  }
}

async function expectRefusal(promise: Promise<unknown>, code: string, label: string) {
  try {
    await promise
  } catch (e) {
    assert(String((e as Error).message).includes(code), `${label} : erreur inattendue ${(e as Error).message}`)
    stats.refusals++
    return
  }
  throw new Failure(`${label} : aucune erreur (attendu ${code})`)
}

/**
 * Invariants de la qualification : un joueur n'a qu'un match à jouer à la fois, contre un joueur de même bilan ;
 * personne ne dépasse les victoires ou défaites prévues ; au plus un exempt par bilan et par round.
 */
async function checkQualification(tournamentId: string, wins: number, losses: number, label: string) {
  const records = await su<{ player_id: string; wins: number; losses: number }>(
    `select player_id, wins, losses from public.qualification_records($1)`,
    [tournamentId],
  )
  const recordOf = new Map(records.map((r) => [r.player_id, r]))
  assert(records.every((r) => r.wins <= wins && r.losses <= losses && !(r.wins === wins && r.losses === losses)),
    `${label} : bilan de qualification impossible`)
  const pending = await su<{ home_player_id: string | null; away_player_id: string | null; round_number: number }>(
    `select m.home_player_id, m.away_player_id, r.round_number from public.matches m
     join public.tournament_rounds r on r.id = m.round_id
     where m.tournament_id = $1 and r.bracket = 'qualification' and m.status = 'pending'`,
    [tournamentId],
  )
  const busy = pending.flatMap((m) => [m.home_player_id, m.away_player_id]).filter(Boolean)
  assert(new Set(busy).size === busy.length, `${label} : un joueur a deux matchs de qualification à jouer`)
  for (const m of pending) {
    // Repêchage tiré d'avance : case pas encore remplie, le joueur déjà arrivé attend (0-1, round 2).
    if (!m.home_player_id || !m.away_player_id) {
      const present = m.home_player_id ?? m.away_player_id
      assert(m.round_number === 2, `${label} : match de qualification incomplet hors repêchage tiré`)
      if (present) {
        const r = recordOf.get(present)
        assert(r && r.wins === 0 && r.losses === 1, `${label} : joueur au repêchage tiré sans bilan 0-1`)
      }
      continue
    }
    const a = recordOf.get(m.home_player_id)
    const b = recordOf.get(m.away_player_id)
    assert(a && b && a.wins === b.wins && a.losses === b.losses, `${label} : match entre joueurs de bilans différents`)
    assert(a.wins + a.losses + 1 === m.round_number, `${label} : match rangé dans le mauvais round`)
    assert(a.wins < wins && a.losses < losses, `${label} : joueur qualifié ou éliminé encore en match`)
  }
  const byes = await su<{ n: number }>(
    `select count(*)::int as n from public.matches m join public.tournament_rounds r on r.id = m.round_id
     where m.tournament_id = $1 and r.bracket = 'qualification' and m.status = 'bye'`,
    [tournamentId],
  )
  stats.qualificationByes = Math.max(stats.qualificationByes, byes[0].n)
  // Repêchage tiré d'avance : chaque match du round 1 a sa case (une seule par case) et le perdant connu y est.
  const links = await su<{ status: string; loser: string | null; in_slot: string | null; target: string | null; slot: string | null }>(
    `select m.status, case when m.winner_player_id = m.home_player_id then m.away_player_id else m.home_player_id end as loser,
            case m.loser_next_slot when 'home' then t.home_player_id else t.away_player_id end as in_slot,
            m.loser_next_match_id as target, m.loser_next_slot as slot
     from public.matches m join public.tournament_rounds r on r.id = m.round_id
     left join public.matches t on t.id = m.loser_next_match_id
     where m.tournament_id = $1 and r.bracket = 'qualification' and r.round_number = 1 and m.status <> 'bye'`,
    [tournamentId],
  )
  if (links.some((l) => l.target)) {
    assert(links.every((l) => l.target), `${label} : repêchage tiré, un match du round 1 sans case`)
    assert(new Set(links.map((l) => `${l.target}:${l.slot}`)).size === links.length, `${label} : deux matchs pour une même case`)
    for (const l of links) {
      const decided = l.status === 'played' || l.status === 'walkover'
      assert(decided ? l.in_slot === l.loser : l.in_slot === null, `${label} : case du repêchage incohérente avec le round 1`)
    }
  }
}

// ---------------------------------------------------------------- Un tournoi complet
async function playTournament(index: number) {
  // Journal des actions du tournoi (affiché avec SIMULATION_DEBUG=1 en cas d'échec).
  const debugLog: string[] = []
  const count = (key: keyof typeof stats) => {
    stats[key]++
    debugLog.push(key)
  }
  const discipline = pick(['mini_pong', 'darts'] as const)
  // Une fois sur quatre : grand tournoi à qualification, aux tailles réelles (33 mini-pong, 36 fléchettes…).
  const big = chance(Number(process.env.SIMULATION_BIG ?? 0.25))
  const playerCount = big ? pick([17, 20, 24, 27, 30, 32, 33, 36, 40]) : 2 + Math.floor(rng() * 15) // 2 à 16
  let format: DrawConfig['format'] = big
    ? 'qualification_knockout'
    : playerCount >= 6 && chance(0.35)
      ? 'qualification_knockout'
      : chance(0.5) && playerCount >= 4
        ? 'pools_knockout'
        : 'knockout'
  const withQualification = format === 'qualification_knockout'
  // Un quart des tournois à qualification avec les réglages du tirage anticipé du repêchage (1V/2D, hors fil de l'eau).
  const repechageReady = chance(0.25)
  const qWins = repechageReady ? 1 : 1 + Math.floor(rng() * 2)
  const qLosses = repechageReady ? 2 : 1 + Math.floor(rng() * 3)
  const qPairing = repechageReady ? pick(['end_of_round', 'manual'] as const) : pick(['continuous', 'end_of_round', 'manual'] as const)
  const qStage = big && discipline === 'darts' && chance(0.6) ? 'groups' : pick(['preliminary', 'none', 'groups'] as const)
  const qGroupSize = pick([3, 4])
  const qGroupQualifiers = 1 + Math.floor(rng() * (qGroupSize - 1))
  let expectedInBracket: number | null = null
  let poolCount: number | null = null
  let qualifiers: number | null = null
  if (format === 'pools_knockout') {
    poolCount = 1 + Math.floor(rng() * Math.min(4, Math.floor(playerCount / 2)))
    const smallest = Math.floor(playerCount / poolCount)
    qualifiers = 1 + Math.floor(rng() * Math.min(smallest, 3))
    if (poolCount * qualifiers < 2) format = 'knockout'
  }
  if (format === 'knockout') {
    poolCount = null
    qualifiers = null
  }
  const config: DrawConfig = {
    format,
    poolCount,
    qualifiersPerPool: qualifiers,
    thirdPlace: chance(0.5),
    consolation: !withQualification && chance(0.5),
    qualification: withQualification ? { wins: qWins, losses: qLosses } : null,
  }

  // Participants : comptes (droits joueur réels) et noms seuls
  const players: string[] = []
  const shuffledAccounts = [...accountPlayer.values()].sort(() => rng() - 0.5)
  for (let i = 0; i < playerCount; i++) {
    if (chance(0.6) && shuffledAccounts.length) players.push(shuffledAccounts.pop() as string)
    else {
      const [row] = await as<{ id: string }>(ADMIN, `insert into public.players (full_name) values ($1) returning id`, [
        `Nom seul ${index}-${i}`,
      ])
      players.push(row.id)
    }
  }
  const [{ id: tournamentId }] = await as<{ id: string }>(
    ADMIN,
    `insert into public.tournaments (name, discipline, format, pool_count, qualifiers_per_pool, qualifier_placement,
       third_place, consolation, default_sets_to_win, default_dart_start, default_dart_double_out,
       qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage, group_size, group_qualifiers)
     values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17) returning id`,
    [
      `Simulation ${index}`,
      discipline,
      format,
      poolCount,
      qualifiers,
      pick(['classic', 'random']),
      config.thirdPlace,
      config.consolation,
      1 + Math.floor(rng() * 3),
      pick([301, 501]),
      chance(0.5),
      withQualification ? qWins : null,
      withQualification ? qLosses : null,
      withQualification ? qPairing : null,
      withQualification ? qStage : null,
      withQualification && qStage === 'groups' ? qGroupSize : null,
      withQualification && qStage === 'groups' ? qGroupQualifiers : null,
    ],
  )
  if (withQualification) count('qualificationTournaments')
  if (big) count('bigTournaments')
  for (const p of players) {
    await as(ADMIN, `insert into public.tournament_entries (tournament_id, player_id) values ($1, $2)`, [tournamentId, p])
  }
  const draw = buildLaunchDraw(players, config, rng)
  await as(ADMIN, `select public.admin_launch_tournament($1, $2::jsonb)`, [tournamentId, JSON.stringify(draw.plan)])
  const label = `tournoi ${index} (${discipline}, ${playerCount} joueurs, ${format}${poolCount ? ` ${poolCount}×${qualifiers}` : ''}${withQualification ? ` ${qWins}V/${qLosses}D ${qPairing} ${qStage}${qStage === 'groups' ? ` ${qGroupSize}/${qGroupQualifiers}` : ''}` : ''}${config.thirdPlace ? ', 3e place' : ''}${config.consolation ? ', consolante' : ''})`

  // Inscrits : augmente avec les ajouts pendant la qualification (doc 09).
  let entryCount = playerCount
  let lateEntries = 0
  let finalPhaseDone = format === 'knockout'
  let finalResetDone = false
  // Repêchage tiré pendant le round 1 (bouton admin) : tenté au plus une fois, dans 60 % des tournois à qualification.
  let repechageTried = !withQualification || !chance(0.6)
  for (let guard = 0; guard < 2000; guard++) {
    const bundle = await loadBundle(tournamentId)
    const roundOf = new Map(bundle.rounds.map((r) => [r.id, r]))
    const playable = bundle.matches.filter((m) => m.status === 'pending' && m.home_player_id && m.away_player_id)
    if (withQualification && !finalPhaseDone) await checkQualification(tournamentId, qWins, qLosses, label)

    if (playable.length === 0 && withQualification && !finalPhaseDone) {
      const standings = qualificationStandings(bundle)
      assert(standings, `${label} : classement de qualification absent`)
      if (!standings.complete) {
        // Mode « par l'admin » : le round est fini, l'admin crée le suivant.
        assert(qPairing === 'manual', `${label} : qualification bloquée sans match jouable (${qPairing})`)
        const [{ admin_qualification_next_round: created }] = await as<{ admin_qualification_next_round: number }>(
          ADMIN,
          `select public.admin_qualification_next_round($1)`,
          [tournamentId],
        )
        assert(created > 0, `${label} : round suivant vide`)
        count('qualificationRoundsByAdmin')
        continue
      }
      if (standings.qualified.length !== expectedQualifierCount(entryCount, qWins, qLosses) && process.env.SIMULATION_DEBUG) {
        console.log(await su(`select r.round_number, m.position, m.status, m.home_player_id, m.away_player_id, m.winner_player_id
          from public.matches m join public.tournament_rounds r on r.id = m.round_id where m.tournament_id = $1 order by 1, 2`, [tournamentId]))
        console.log(debugLog.join('\n'))
      }
      assert(
        standings.qualified.length === expectedQualifierCount(entryCount, qWins, qLosses),
        `${label} : ${standings.qualified.length} qualifiés (attendu ${expectedQualifierCount(entryCount, qWins, qLosses)})`,
      )
      const qualificationMatch = bundle.matches.find((m) => roundOf.get(m.round_id)?.bracket === 'qualification' && m.status === 'played')
      if (standings.qualified.length < 2) {
        // Trop peu de qualifiés pour un tableau (réglages extrêmes) : rien de plus à jouer.
        await expectRefusal(
          as(ADMIN, `select public.admin_generate_qualification_final($1, $2::jsonb)`, [tournamentId, '{"pools":[],"rounds":[],"matches":[]}']),
          'INVALID_PLAN',
          label,
        )
        count('tournaments')
        return label
      }
      const layouts = qStage === 'groups' ? groupStageLayouts(bundle) : []
      if (qStage === 'groups' && layouts.length === 0) {
        // Trop peu de qualifiés pour des parties à plusieurs : rien de plus à jouer.
        count('tournaments')
        return label
      }
      const layoutIndex = layouts.length ? Math.floor(rng() * Math.min(3, layouts.length)) : 0
      const final = computeQualificationFinal(bundle, layoutIndex)
      assert(final.ok, `${label} : phase finale impossible (${final.ok ? '' : final.problems.join(' ; ')})`)
      expectedInBracket = layouts.length ? layouts[layoutIndex].toBracket : standings.qualified.length
      if (layouts.length) count('groupStages')
      await as(ADMIN, `select public.admin_generate_qualification_final($1, $2::jsonb)`, [tournamentId, JSON.stringify(final.draw.plan)])
      count('finalPhases')
      if (!finalResetDone && chance(0.33)) {
        await as(ADMIN, `select public.admin_reset_final_phase($1)`, [tournamentId])
        await as(ADMIN, `select public.admin_generate_qualification_final($1, $2::jsonb)`, [tournamentId, JSON.stringify(final.draw.plan)])
        finalResetDone = true
        count('finalPhaseResets')
      }
      if (qualificationMatch) {
        await expectRefusal(as(ADMIN, `select public.clear_match_result($1)`, [qualificationMatch.id]), 'FINAL_PHASE_EXISTS', label)
      }
      finalPhaseDone = true
      continue
    }

    // Qualification : l'admin tire le repêchage d'avance (1 victoire / 2 défaites, hors « au fil de l'eau »,
    // tant que le repêchage n'a aucun match) ; chaque match du round 1 reçoit une case « perdant de ».
    if (!repechageTried && !finalPhaseDone && chance(0.25)) {
      repechageTried = true
      const [{ later, real }] = await su<{ later: number; real: number }>(
        `select count(*) filter (where r.round_number >= 2)::int as later,
                count(*) filter (where r.round_number = 1 and m.status <> 'bye')::int as real
         from public.matches m join public.tournament_rounds r on r.id = m.round_id
         where m.tournament_id = $1 and r.bracket = 'qualification'`,
        [tournamentId],
      )
      const call = as<{ admin_draw_qualification_repechage: number }>(
        ADMIN,
        `select public.admin_draw_qualification_repechage($1)`,
        [tournamentId],
      )
      if (qWins !== 1 || qLosses !== 2 || qPairing === 'continuous') {
        await expectRefusal(call, 'REPECHAGE_DRAW_NOT_ALLOWED', label)
        count('qualificationRepechageRefusals')
        continue
      }
      if (later > 0) {
        await expectRefusal(call, 'REPECHAGE_ALREADY_STARTED', label)
        count('qualificationRepechageRefusals')
        continue
      }
      const [{ admin_draw_qualification_repechage: created }] = await call
      assert(created === Math.ceil(real / 2), `${label} : repêchage tiré, ${created} matchs pour ${real} perdants à venir`)
      await expectRefusal(
        as(ADMIN, `select public.admin_draw_qualification_repechage($1)`, [tournamentId]),
        'REPECHAGE_ALREADY_DRAWN',
        label,
      )
      count('qualificationRepechageDraws')
      continue
    }

    // Qualification : parfois, l'admin ajoute des joueurs pendant le round 1 (doc 09). Le 1er affronte
    // l'exempté s'il y en a un, les autres s'affrontent ; un mauvais nombre de joueurs est refusé.
    if (withQualification && !finalPhaseDone && lateEntries < 2 && chance(0.06)) {
      const [round1] = await su<{ open: boolean; bye_player: string | null; bye_id: string | null }>(
        `select exists (select 1 from public.matches m where m.round_id = r.id and m.status = 'pending') as open,
                (select m.home_player_id from public.matches m where m.round_id = r.id and m.status = 'bye' limit 1) as bye_player,
                (select m.id from public.matches m where m.round_id = r.id and m.status = 'bye' limit 1) as bye_id
         from public.tournament_rounds r where r.tournament_id = $1 and r.bracket = 'qualification' and r.round_number = 1`,
        [tournamentId],
      )
      const hasBye = Boolean(round1.bye_player)
      const wrongCount = chance(0.2)
      const howMany = hasBye ? (wrongCount ? 2 : pick([1, 1, 3])) : wrongCount ? 1 : pick([2, 2, 4])
      const fresh: string[] = []
      for (let i = 0; i < howMany; i++) {
        const [row] = await as<{ id: string }>(ADMIN, `insert into public.players (full_name) values ($1) returning id`, [
          `Ajout ${index}-${guard}-${i}`,
        ])
        fresh.push(row.id)
      }
      const call = as<{ admin_add_qualification_players: number }>(
        ADMIN,
        `select public.admin_add_qualification_players($1, $2::uuid[])`,
        [tournamentId, fresh],
      )
      if (!round1.open) {
        // Round 1 terminé : ajout fermé (vérifié une fois par tournoi).
        await expectRefusal(call, 'LATE_ENTRY_CLOSED', label)
        lateEntries = 2
        continue
      } else if (wrongCount) {
        await expectRefusal(call, 'LATE_ENTRY_ODD', label)
        continue
      } else {
        const byePlayedSince = hasBye
          ? (
              await su(
                `select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
                 where m.tournament_id = $1 and r.bracket = 'qualification' and r.round_number > 1
                   and $2 in (m.home_player_id, m.away_player_id) and m.status in ('played', 'walkover')`,
                [tournamentId, round1.bye_player],
              )
            ).length > 0
          : false
        if (byePlayedSince) {
          await expectRefusal(call, 'LATE_ENTRY_BYE_PLAYED', label)
          continue
        }
        const [{ admin_add_qualification_players: created }] = await call
        assert(created === Math.ceil(howMany / 2), `${label} : ajout tardif, ${created} matchs créés pour ${howMany} joueurs`)
        entryCount += howMany
        lateEntries++
        count('qualificationLateEntries')
        stats.qualificationLatePlayers += howMany
        const r1 = await su<{ status: string; home_player_id: string; away_player_id: string | null }>(
          `select m.status, m.home_player_id, m.away_player_id from public.matches m
           join public.tournament_rounds r on r.id = m.round_id
           where m.tournament_id = $1 and r.bracket = 'qualification' and r.round_number = 1`,
          [tournamentId],
        )
        assert(!r1.some((m) => m.status === 'bye'), `${label} : un exempt reste au round 1 après l'ajout`)
        for (const id of fresh) {
          assert(
            r1.some((m) => m.status === 'pending' && [m.home_player_id, m.away_player_id].includes(id)),
            `${label} : joueur ajouté sans match au round 1`,
          )
        }
        if (hasBye) {
          const [converted] = await su<Match>(`select * from public.matches where id = $1`, [round1.bye_id])
          assert(
            converted.status === 'pending' &&
              [converted.home_player_id, converted.away_player_id].includes(round1.bye_player) &&
              fresh.some((id) => [converted.home_player_id, converted.away_player_id].includes(id)),
            `${label} : exempt mal transformé en match`,
          )
          count('qualificationLateByesCancelled')
        }
        continue
      }
    }

    // Qualification : parfois, l'admin donne l'exemption à un autre joueur de même bilan.
    if (withQualification && !finalPhaseDone && chance(0.05)) {
      const swap = await su<{ bye_id: string; player_id: string }>(
        `select b.id as bye_id, x.player_id
         from public.matches b
         join public.tournament_rounds r on r.id = b.round_id and r.bracket = 'qualification'
         join public.matches o on o.round_id = b.round_id and o.status = 'pending'
         cross join lateral (values (o.home_player_id), (o.away_player_id)) x (player_id)
         join public.qualification_records($1) qa on qa.player_id = b.home_player_id
         join public.qualification_records($1) qb on qb.player_id = x.player_id
         where b.tournament_id = $1 and b.status = 'bye' and qa.wins - 1 = qb.wins and qa.losses = qb.losses
           and not exists (select 1 from public.matches l join public.tournament_rounds lr on lr.id = l.round_id
                           where l.tournament_id = $1 and lr.bracket = 'qualification' and lr.round_number > r.round_number
                             and b.home_player_id in (l.home_player_id, l.away_player_id))
         limit 1`,
        [tournamentId],
      )
      if (swap.length) {
        await as(ADMIN, `select public.admin_swap_qualification_bye($1, $2)`, [swap[0].bye_id, swap[0].player_id])
        const [after] = await su<Match>(`select * from public.matches where id = $1`, [swap[0].bye_id])
        assert(after.home_player_id === swap[0].player_id && after.winner_player_id === swap[0].player_id, `${label} : exempt mal échangé`)
        count('qualificationByeSwaps')
        continue
      }
    }

    // Qualification : parfois, l'admin échange deux joueurs du round 1 qui n'ont pas encore joué
    // (deux matchs à jouer, ou l'exempté et un joueur). Un joueur dont le match est joué est refusé.
    if (withQualification && !finalPhaseDone && chance(0.05)) {
      const r1 = await su<Match>(
        `select m.* from public.matches m join public.tournament_rounds r on r.id = m.round_id
         where m.tournament_id = $1 and r.bracket = 'qualification' and r.round_number = 1`,
        [tournamentId],
      )
      const open = r1.filter((m) => m.status === 'pending' || m.status === 'bye')
      const done = r1.filter((m) => m.status === 'played' || m.status === 'walkover')
      if (done.length && chance(0.2)) {
        const played = pick(done).home_player_id as string
        const other = open.length ? (pick(open).home_player_id as string) : played
        await expectRefusal(
          as(ADMIN, `select public.admin_swap_qualification_players($1, $2, $3)`, [tournamentId, played, other]),
          'PLAYER_SWAP_NOT_ALLOWED',
          label,
        )
        count('qualificationPlayerSwapRefusals')
        continue
      }
      if (open.length >= 2) {
        const [ma, mb] = [...open].sort(() => rng() - 0.5)
        const side = (m: Match) => (m.away_player_id && chance(0.5) ? m.away_player_id : m.home_player_id) as string
        const a = side(ma)
        const b = side(mb)
        const byeInvolved = ma.status === 'bye' || mb.status === 'bye'
        const call = as(ADMIN, `select public.admin_swap_qualification_players($1, $2, $3)`, [tournamentId, a, b])
        if (byeInvolved) {
          // L'exempté ne doit pas être déjà engagé plus loin (réglages à 2 ou 3 victoires).
          const byePlayer = (ma.status === 'bye' ? ma : mb).home_player_id as string
          const later = await su(
            `select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
             where m.tournament_id = $1 and r.bracket = 'qualification' and r.round_number > 1
               and $2 in (m.home_player_id, m.away_player_id)`,
            [tournamentId, byePlayer],
          )
          if (later.length) {
            await expectRefusal(call, 'BYE_SWAP_NOT_ALLOWED', label)
            count('qualificationPlayerSwapRefusals')
            continue
          }
        }
        await call
        const [na] = await su<Match>(`select * from public.matches where id = $1`, [ma.id])
        const [nb] = await su<Match>(`select * from public.matches where id = $1`, [mb.id])
        const playersOf = (m: Match) => [m.home_player_id, m.away_player_id]
        assert(
          playersOf(na).includes(b) && !playersOf(na).includes(a) && playersOf(nb).includes(a) && !playersOf(nb).includes(b),
          `${label} : échange de joueurs mal fait`,
        )
        assert(na.status === ma.status && nb.status === mb.status, `${label} : échange de joueurs, statut changé`)
        count(byeInvolved ? 'qualificationPlayerSwapsWithBye' : 'qualificationPlayerSwaps')
        continue
      }
    }

    // Parties à plusieurs : saisie du classement (joueur de la partie ou admin), parfois corrigée ou au compteur.
    const pendingGroups = (bundle.groups ?? []).filter((g) => g.status === 'pending')
    if (finalPhaseDone && pendingGroups.length && (playable.length === 0 || chance(0.4))) {
      const group = pick(pendingGroups)
      const members = group.players.map((p) => p.player_id)
      // Remplacement d'un joueur d'une partie pas encore jouée.
      if (chance(0.04)) {
        const replaced = pick(members)
        const [fresh] = await as<{ id: string }>(ADMIN, `insert into public.players (full_name) values ($1) returning id`, [
          `Remplaçant partie ${index}-${guard}`,
        ])
        await as(ADMIN, `select public.admin_replace_player($1, $2, $3)`, [tournamentId, replaced, fresh.id])
        const inGroup = await su(`select 1 from public.match_group_players where group_id = $1 and player_id = $2`, [group.id, fresh.id])
        const stillIn = await su(`select 1 from public.match_group_players where group_id = $1 and player_id = $2`, [group.id, replaced])
        assert(inGroup.length === 1 && stillIn.length === 0, `${label} : remplacement absent de la partie ${group.label}`)
        count('groupReplacements')
        continue
      }
      // Forfait global d'un joueur de la partie : classé d'office derrière les autres.
      if (chance(0.03)) {
        const forfeiter = pick(members)
        await as(ADMIN, `select public.admin_forfeit_player($1, $2)`, [tournamentId, forfeiter])
        const [flag] = await su<{ forfeit: boolean }>(
          `select forfeit from public.match_group_players where group_id = $1 and player_id = $2`,
          [group.id, forfeiter],
        )
        assert(flag?.forfeit, `${label} : forfait absent de la partie ${group.label}`)
        count('groupForfeits')
        continue
      }
      const forfeits = group.players.filter((p) => p.forfeit).map((p) => p.player_id)
      const active = members.filter((id) => !forfeits.includes(id))
      const shuffledRanking = () => [...[...active].sort(() => rng() - 0.5), ...forfeits]
      const concerned = active.map((id) => profileOfPlayer.get(id)).filter((id): id is string => Boolean(id))
      const actor = concerned.length && chance(0.6) ? pick(concerned) : ADMIN
      const ranking = shuffledRanking()
      if (forfeits.length && active.length && chance(0.3)) {
        await expectRefusal(
          as(ADMIN, `select public.submit_group_result($1, $2::uuid[])`, [group.id, [forfeits[0], ...ranking.filter((id) => id !== forfeits[0])]]),
          'FORFEIT_NOT_LAST',
          label,
        )
        count('groupRefusals')
      }
      // Joueur extérieur à la partie, classement incomplet ou avec un intrus : refusés.
      const outsider = [...accountPlayer].find(([, p]) => !members.includes(p))
      if (outsider && chance(0.1)) {
        await expectRefusal(as(outsider[0], `select public.submit_group_result($1, $2::uuid[])`, [group.id, ranking]), 'NOT_MY_MATCH', label)
        count('groupRefusals')
      }
      if (chance(0.05)) {
        const wrong = chance(0.5) ? ranking.slice(1) : [...ranking.slice(1), outsider?.[1] ?? randomUUID()]
        await expectRefusal(as(ADMIN, `select public.submit_group_result($1, $2::uuid[])`, [group.id, wrong]), 'INVALID_RANKING', label)
        count('groupRefusals')
      }
      if (discipline === 'darts' && active.length >= 2 && chance(0.3)) {
        // Partie jouée jusqu'au bout (sans les forfaits, classés ensuite d'office) : tous finissent sauf le dernier.
        const playedRanking = ranking.filter((id) => active.includes(id))
        await as(actor, `select public.record_dart_group($1, $2, now(), $3::jsonb)`, [
          group.id,
          randomUUID(),
          JSON.stringify(
            playedRanking.map((id, i) => {
              const remaining = i === playedRanking.length - 1 ? 40 : 0
              return { player_id: id, rank: i + 1, remaining, darts: 30 + i * 3, points: 301 - remaining }
            }),
          ),
        ])
        count('groupsByCounter')
      } else {
        await as(actor, `select public.submit_group_result($1, $2::uuid[])`, [group.id, ranking])
        count('groupsPlayed')
        if (chance(0.15)) {
          const corrected = shuffledRanking()
          await as(actor, `select public.submit_group_result($1, $2::uuid[])`, [group.id, corrected])
          ranking.splice(0, ranking.length, ...corrected)
          count('groupCorrections')
        }
      }
      // Second téléphone sur une partie déjà enregistrée : refusé.
      if (discipline === 'darts' && chance(0.2)) {
        await expectRefusal(
          as(actor, `select public.record_dart_group($1, $2, now(), $3::jsonb)`, [
            group.id,
            randomUUID(),
            JSON.stringify(members.map((id, i) => ({ player_id: id, rank: i + 1, remaining: i === members.length - 1 ? 40 : 0, darts: 30, points: 1 }))),
          ]),
          'GROUP_ALREADY_PLAYED',
          label,
        )
        count('groupRefusals')
      }
      if (actor !== ADMIN) {
        // Un autre joueur de la partie ne corrige pas le classement saisi par l'auteur.
        const other = concerned.find((c) => c !== actor)
        if (other && chance(0.3)) {
          await expectRefusal(as(other, `select public.submit_group_result($1, $2::uuid[])`, [group.id, ranking]), 'RESULT_LOCKED', label)
          count('groupRefusals')
        }
        // L'auteur, passé 5 minutes : correction refusée.
        if (chance(0.1)) {
          await su(`update public.match_groups set result_first_at = now() - interval '6 minutes' where id = $1`, [group.id])
          await expectRefusal(as(actor, `select public.clear_group_result($1)`, [group.id]), 'RESULT_LOCKED', label)
          count('groupRefusals')
        }
      }
      // Effacement (auteur dans les 5 minutes ou admin) : la partie est à rejouer, ses places du tableau se vident.
      if (chance(0.1)) {
        const [state] = await su<{ result_first_at: Date }>(`select result_first_at from public.match_groups where id = $1`, [group.id])
        const clearer = actor !== ADMIN && Date.now() - new Date(state.result_first_at).getTime() < 4 * 60_000 ? actor : ADMIN
        await as(clearer, `select public.clear_group_result($1)`, [group.id])
        const [cleared] = await su<{ status: string; ranked: number }>(
          `select g.status, (select count(rank)::int from public.match_group_players where group_id = g.id) as ranked
           from public.match_groups g where g.id = $1`,
          [group.id],
        )
        assert(cleared.status === 'pending' && cleared.ranked === 0, `${label} : partie ${group.label} mal effacée`)
        for (const link of group.links) {
          const [next] = await su<Match>(`select * from public.matches where id = $1`, [link.next_match_id])
          assert((link.next_slot === 'home' ? next.home_player_id : next.away_player_id) === null, `${label} : place de la partie ${group.label} non vidée`)
        }
        count('groupClears')
        continue
      }
      // Qualifiés placés à leur place du tableau.
      for (const link of group.links) {
        const [next] = await su<Match>(`select * from public.matches where id = $1`, [link.next_match_id])
        const placed = link.next_slot === 'home' ? next.home_player_id : next.away_player_id
        assert(placed === ranking[link.rank - 1], `${label} : qualifié de la partie ${group.label} mal placé`)
      }
      continue
    }

    if (playable.length === 0) {
      if (finalPhaseDone) break
      // Poules terminées : départages, puis phase finale.
      for (const { pool, result } of poolStandings(bundle)) {
        assert(result.complete, `${label} : poule ${pool.label} incomplète sans match jouable`)
        for (const group of result.pendingTies) {
          const ranking = [...group].sort(() => rng() - 0.5)
          const concerned = group.map((p) => profileOfPlayer.get(p)).filter((p): p is string => Boolean(p))
          const actor = discipline === 'darts' && concerned.length && chance(0.7) ? pick(concerned) : ADMIN
          if (discipline === 'darts' && chance(0.5)) {
            // Départage joué au compteur (ordre de jeu aléatoire), jusqu'au bout.
            const poolRound = bundle.rounds.find((r) => r.bracket === 'pool') as { dart_start: number }
            const gameId = randomUUID()
            const players = dartPlayers([...group].sort(() => rng() - 0.5), ranking, poolRound.dart_start)
            await as(actor, `select public.record_dart_tiebreak($1, $2, now(), $3::jsonb)`, [pool.id, gameId, JSON.stringify(players)])
            const [linked] = await su<{ ranking: string[] }>(
              `select t.ranking from public.dart_games g join public.pool_tiebreaks t on t.id = g.tiebreak_id where g.id = $1`,
              [gameId],
            )
            assert(linked && linked.ranking.join() === ranking.join(), `${label} : départage au compteur mal enregistré`)
            // Second téléphone : refusé.
            await expectRefusal(
              as(actor, `select public.record_dart_tiebreak($1, $2, now(), $3::jsonb)`, [pool.id, randomUUID(), JSON.stringify(players)]),
              'TIEBREAK_ALREADY_SET',
              label,
            )
            count('dartTiebreaksByCounter')
          } else {
            await as(actor, `select public.submit_pool_tiebreak($1, $2::uuid[])`, [pool.id, ranking])
          }
          count('tiebreaks')
        }
      }
      const final = computeFinalPhase(await loadBundle(tournamentId))
      assert(final.ok, `${label} : phase finale impossible (${final.ok ? '' : final.problems.join(' ; ')})`)
      await as(ADMIN, `select public.admin_generate_final_phase($1, $2::jsonb)`, [tournamentId, JSON.stringify(final.draw.plan)])
      count('finalPhases')
      // Une fois sur trois : annulation puis nouvelle génération (aucun match de la phase finale n'est joué).
      if (!finalResetDone && chance(0.33)) {
        await as(ADMIN, `select public.admin_reset_final_phase($1)`, [tournamentId])
        await as(ADMIN, `select public.admin_generate_final_phase($1, $2::jsonb)`, [tournamentId, JSON.stringify(final.draw.plan)])
        finalResetDone = true
        count('finalPhaseResets')
      }
      // Résultats de poule figés
      const poolMatch = bundle.matches.find((m) => m.pool_id && m.status === 'played')
      if (poolMatch) {
        await expectRefusal(as(ADMIN, `select public.clear_match_result($1)`, [poolMatch.id]), 'FINAL_PHASE_EXISTS', label)
      }
      finalPhaseDone = true
      continue
    }

    const match = pick(playable)
    const round = roundOf.get(match.round_id)
    assert(round, 'tour introuvable')

    // Au passage : lieu/horaire proposé par un joueur, inversion domicile/extérieur par l'admin.
    if (chance(0.2)) {
      const day = 1 + Math.floor(rng() * 5) // 1er au 5 février 2027 : lundi → vendredi
      const time = pick(timeSlots())
      await as(actorFor(match), `select public.set_match_schedule($1, $2::timestamptz, $3)`, [
        match.id,
        `2027-02-0${day} ${time}:00 Europe/Paris`,
        locationId,
      ])
      count('schedules')
    }
    // Forfait (admin) sur un match en attente d'un adversaire : qualifié d'office à son arrivée.
    const waiting = bundle.matches.filter(
      (m) => m.status === 'pending' && Boolean(m.home_player_id) !== Boolean(m.away_player_id),
    )
    if (waiting.length && chance(0.04)) {
      const w = pick(waiting)
      await as(ADMIN, `select public.admin_set_walkover($1, $2)`, [w.id, w.home_player_id ?? w.away_player_id])
      count('walkoversAwaitingOpponent')
      continue
    }
    // Forfait d'un joueur sur tous ses matchs non joués (compte désactivé non remplacé).
    if (chance(0.01)) {
      const forfeiter = pick([match.home_player_id, match.away_player_id] as string[])
      const n = await as<{ admin_forfeit_player: number }>(ADMIN, `select public.admin_forfeit_player($1, $2)`, [
        tournamentId,
        forfeiter,
      ])
      assert(n[0].admin_forfeit_player >= 1, 'forfait global sans effet')
      const left = await su(
        `select 1 from public.matches where tournament_id = $1 and status = 'pending' and $2 in (home_player_id, away_player_id)
           and not (pool_id is not null and public.has_final_phase(tournament_id))`,
        [tournamentId, forfeiter],
      )
      assert(left.length === 0, 'forfait global : il reste des matchs à jouer')
      count('playerForfeits')
      continue
    }
    // Forfait d'un joueur sur ce match, ou annulation (poules), puis parfois rétablissement.
    if (chance(0.06)) {
      const cancel = Boolean(match.pool_id) && chance(0.4)
      if (cancel) {
        await as(ADMIN, `select public.admin_cancel_match($1)`, [match.id])
        count('cancellations')
      } else {
        await as(ADMIN, `select public.admin_set_walkover($1, $2)`, [match.id, pick([match.home_player_id, match.away_player_id])])
        count('walkovers')
        await checkAdvancement(match.id)
      }
      if (chance(0.25)) {
        await as(ADMIN, `select public.admin_reopen_match($1)`, [match.id])
        count('reopenings')
      }
      continue
    }

    // Remplacement d'un joueur en cours de tournoi (ses matchs joués restent à son nom).
    if (chance(0.03)) {
      const replaced = pick([match.home_player_id, match.away_player_id] as string[])
      const [fresh] = await as<{ id: string }>(ADMIN, `insert into public.players (full_name) values ($1) returning id`, [
        `Remplaçant ${index}-${guard}`,
      ])
      if (round.bracket === 'qualification') {
        const results = await su(
          `select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
           where m.tournament_id = $1 and r.bracket = 'qualification' and m.status in ('played', 'walkover', 'bye')
             and $2 in (m.home_player_id, m.away_player_id)`,
          [tournamentId, replaced],
        )
        if (results.length) {
          await expectRefusal(
            as(ADMIN, `select public.admin_replace_player($1, $2, $3)`, [tournamentId, replaced, fresh.id]),
            'QUALIFICATION_REPLACE_LOCKED',
            label,
          )
          continue
        }
      }
      await as(ADMIN, `select public.admin_replace_player($1, $2, $3)`, [tournamentId, replaced, fresh.id])
      const [after] = await su<Match>(`select * from public.matches where id = $1`, [match.id])
      assert([after.home_player_id, after.away_player_id].includes(fresh.id), 'remplacement : remplaçant absent du match')
      count('replacements')
      continue
    }
    if (chance(0.1)) {
      await as(ADMIN, `select public.admin_swap_home_away($1)`, [match.id])
      count('swaps')
      continue
    }

    const actor = actorFor(match)
    // Un joueur hors du match ne peut pas saisir.
    const outsider = [...accountPlayer].find(([, p]) => p !== match.home_player_id && p !== match.away_player_id)
    if (outsider && chance(0.05)) {
      await expectRefusal(
        as(outsider[0], `select public.submit_match_result($1, $2, $3::jsonb)`, [
          match.id,
          match.home_player_id,
          discipline === 'darts' ? null : JSON.stringify(randomSets(round.sets_to_win, true)),
        ]),
        'NOT_MY_MATCH',
        label,
      )
    }
    const homeWins = chance(0.5)
    const byCounter = discipline === 'darts' && chance(0.4)
    if (byCounter) {
      const legs = await submitByCounter(actor, match, round, homeWins)
      count('dartMatchesByCounter')
      // Second téléphone sur le même match : le premier résultat validé est conservé.
      const other = actorFor(match)
      await expectRefusal(
        as(other, `select public.record_dart_match($1, $2::jsonb)`, [
          match.id,
          JSON.stringify(legs.map((l) => ({ ...l, game_id: randomUUID() }))),
        ]),
        'MATCH_ALREADY_PLAYED',
        label,
      )
    } else {
      await submit(actor, match, discipline, round.sets_to_win, homeWins)
    }
    if (actor === ADMIN) count('byAdmin')
    else count('byPlayer')
    count('matches')
    await checkAdvancement(match.id)

    // Correction immédiate par l'auteur (vainqueur inversé), ou effacement puis nouvelle saisie.
    if (chance(0.12)) {
      await submit(actor, match, discipline, round.sets_to_win, !homeWins)
      count('corrections')
      await checkAdvancement(match.id)
      const linked = await su(`select 1 from public.dart_games where match_id = $1`, [match.id])
      assert(linked.length === 0, 'correction manuelle : manches du compteur restées liées au match')
    } else if (chance(0.05)) {
      await as(actor, `select public.clear_match_result($1)`, [match.id])
      count('clears')
      const [cleared] = await su<Match>(`select * from public.matches where id = $1`, [match.id])
      assert(cleared.status === 'pending' && !cleared.winner_player_id, 'effacement incomplet')
      if (cleared.next_match_id) {
        const [n] = await su<Match>(`select * from public.matches where id = $1`, [cleared.next_match_id])
        assert(n[`${cleared.next_slot}_player_id` as 'home_player_id'] === null, 'effacement : vainqueur resté au tour suivant')
      }
      await submit(actor, match, discipline, round.sets_to_win, homeWins)
      await checkAdvancement(match.id)
    }
    // L'adversaire (compte) ne peut pas corriger un résultat saisi par l'autre.
    const opponent = [match.home_player_id, match.away_player_id]
      .map((p) => (p ? profileOfPlayer.get(p) : undefined))
      .find((p) => p && p !== actor)
    if (opponent && actor !== ADMIN && chance(0.1)) {
      await expectRefusal(as(opponent, `select public.clear_match_result($1)`, [match.id]), 'RESULT_LOCKED', label)
    }
  }

  // ---------------------------------------------------------------- Fin du tournoi : invariants
  const end = await loadBundle(tournamentId)
  const roundOf = new Map(end.rounds.map((r) => [r.id, r]))
  // Parties à plusieurs : toutes jouées, chaque qualifié à sa place du tableau, classements complets.
  for (const group of end.groups ?? []) {
    assert(group.status === 'played', `${label} : partie ${group.label} non jouée en fin de tournoi`)
    const ranks = group.players.map((p) => p.rank).sort()
    assert(ranks.join() === group.players.map((_, i) => i + 1).join(), `${label} : classement de la partie ${group.label} incomplet`)
    for (const link of group.links) {
      const next = end.matches.find((m) => m.id === link.next_match_id) as Match
      // Le joueur est dans le match prévu (l'admin a pu inverser domicile et extérieur), sauf s'il a été
      // remplacé ensuite : la partie garde son classement, le tableau le remplaçant.
      const expectedPlayer = group.players.find((p) => p.rank === link.rank)?.player_id ?? null
      const entered = await su(`select 1 from public.tournament_entries where tournament_id = $1 and player_id = $2`, [
        tournamentId,
        expectedPlayer,
      ])
      assert(
        [next.home_player_id, next.away_player_id].includes(expectedPlayer) || entered.length === 0,
        `${label} : ${link.rank}e de la partie ${group.label} absent du tableau`,
      )
    }
  }
  for (const m of end.matches) {
    assert(['played', 'bye', 'walkover', 'cancelled'].includes(m.status), `${label} : match resté « ${m.status} »`)
    if (m.status !== 'cancelled') assert(m.winner_player_id, `${label} : match « ${m.status} » sans vainqueur`)
    if (m.status === 'cancelled') assert(m.pool_id, `${label} : match de tableau annulé`)
    // Score en manches : uniquement pour un match de fléchettes joué, cohérent avec le vainqueur et le format.
    const legs = m as Match & { home_legs: number | null; away_legs: number | null }
    if (discipline === 'darts' && m.status === 'played') {
      const toWin = roundOf.get(m.round_id)?.sets_to_win
      const winnerLegs = m.winner_player_id === m.home_player_id ? legs.home_legs : legs.away_legs
      const loserLegs = m.winner_player_id === m.home_player_id ? legs.away_legs : legs.home_legs
      assert(winnerLegs === toWin && loserLegs !== null && loserLegs < (toWin as number), `${label} : score en manches incohérent`)
      const linked = await su(`select 1 from public.dart_games where match_id = $1`, [m.id])
      assert(linked.length === 0 || linked.length === (legs.home_legs as number) + (legs.away_legs as number),
        `${label} : manches du compteur et score du match différents`)
    } else {
      assert(legs.home_legs === null && legs.away_legs === null, `${label} : score en manches sur un match ${m.status}`)
    }
  }
  const main = end.rounds.filter((r) => r.bracket === 'main')
  const lastMain = main.reduce((a, b) => (a.round_number > b.round_number ? a : b))
  const finals = end.matches.filter((m) => m.round_id === lastMain.id)
  assert(finals.length === 1 && finals[0].winner_player_id, `${label} : pas de champion`)
  // Tableau principal : chaque joueur perd au plus une fois ; le champion ne perd jamais.
  const mainLosses = new Map<string, number>()
  for (const m of end.matches.filter(
    (x) => roundOf.get(x.round_id)?.bracket === 'main' && (x.status === 'played' || x.status === 'walkover'),
  )) {
    const loser = m.winner_player_id === m.home_player_id ? m.away_player_id : m.home_player_id
    mainLosses.set(loser as string, (mainLosses.get(loser as string) ?? 0) + 1)
  }
  assert([...mainLosses.values()].every((n) => n === 1), `${label} : un joueur a perdu deux fois dans le tableau principal`)
  assert(!mainLosses.has(finals[0].winner_player_id as string), `${label} : le champion a perdu un match`)
  // Nombre de joueurs au 1er tour du tableau principal = inscrits (élimination) ou qualifiés (poules).
  const mainPlayers = new Set(
    end.matches
      .filter((x) => roundOf.get(x.round_id)?.bracket === 'main' && roundOf.get(x.round_id)?.round_number === 1)
      .flatMap((x) => [x.home_player_id, x.away_player_id])
      .filter(Boolean),
  )
  const expected =
    format === 'knockout'
      ? playerCount
      : withQualification
        ? (expectedInBracket ?? expectedQualifierCount(entryCount, qWins, qLosses))
        : (poolCount as number) * (qualifiers as number)
  assert(mainPlayers.size === expected, `${label} : ${mainPlayers.size} joueurs au 1er tour du tableau principal (attendu ${expected})`)
  // Classements de poule : chaque match de poule joué compte pour au moins un joueur classé ;
  // le total des victoires des joueurs classés = matchs joués moins les victoires de joueurs remplacés.
  if (format === 'pools_knockout') {
    for (const { pool, result } of poolStandings(end)) {
      const ranked = new Set(result.rows.map((r) => r.playerId))
      const poolMatches = end.matches.filter((m) => m.pool_id === pool.id && (m.status === 'played' || m.status === 'walkover'))
      const expectedWins = poolMatches.filter((m) => ranked.has(m.winner_player_id as string)).length
      const expectedPlayed = poolMatches.reduce(
        (n, m) => n + (ranked.has(m.home_player_id as string) ? 1 : 0) + (ranked.has(m.away_player_id as string) ? 1 : 0),
        0,
      )
      assert(result.rows.reduce((n, r) => n + r.wins, 0) === expectedWins, `${label} : victoires de poule ${pool.label} mal comptées`)
      assert(result.rows.reduce((n, r) => n + r.played, 0) === expectedPlayed, `${label} : matchs de poule ${pool.label} mal comptés`)
    }
  }
  // Format de jeu verrouillé sur les tours joués.
  const playedRound = end.rounds.find((r) =>
    end.matches.some((m) => m.round_id === r.id && (m.status === 'played' || m.status === 'walkover')),
  )
  if (playedRound) {
    await expectRefusal(
      as(ADMIN, `update public.tournament_rounds set dart_start = case dart_start when 301 then 501 else 301 end where id = $1`, [
        playedRound.id,
      ]),
      'ROUND_LOCKED',
      label,
    )
  }
  await as(ADMIN, `select public.admin_set_tournament_status($1, 'finished')`, [tournamentId])
  // Tournoi terminé : saisie joueur refusée.
  const someone = end.matches.find((m) => m.status === 'played' && m.home_player_id && profileOfPlayer.get(m.home_player_id))
  if (someone) {
    await expectRefusal(
      as(profileOfPlayer.get(someone.home_player_id as string) as string, `select public.clear_match_result($1)`, [someone.id]),
      'TOURNAMENT_CLOSED',
      label,
    )
  }
  count('tournaments')
  return label
}

// ---------------------------------------------------------------- Elo et matchs classés
/**
 * Matchs classés aléatoires (saisies, corrections, suppressions, limite quotidienne) entre les comptes,
 * puis comparaison de l'Elo calculé par la base (tournois + matchs classés) avec le calcul de référence du site.
 */
async function playRankedAndCheckElo() {
  const today = new Map<string, number>() // paire|discipline → matchs du jour
  const mine: { id: string; author: string; discipline: string; key: string }[] = []
  for (let i = 0; i < 120; i++) {
    const discipline = pick(['mini_pong', 'darts'] as const)
    const author = pick(accounts)
    const opponent = pick(accounts.filter((a) => a !== author))
    const key = [author, opponent].sort().join('|') + discipline
    const id = randomUUID()
    const winnerHome = chance(0.5)
    const score =
      discipline === 'mini_pong'
        ? winnerHome
          ? { home: 11, away: Math.floor(rng() * 10) }
          : { home: Math.floor(rng() * 10), away: 11 }
        : { winner: winnerHome ? 'home' : 'away', loser_remaining: chance(0.5) ? 1 + Math.floor(rng() * 300) : null }
    const record = as(author, `select public.record_ranked_match($1, $2, $3, $4, $5)`, [id, discipline, author, opponent, score])
    if ((today.get(key) ?? 0) >= 3) {
      await expectRefusal(record, 'RANKED_DAILY_LIMIT', 'match classé')
      stats.rankedLimitRefusals++
      continue
    }
    await record
    today.set(key, (today.get(key) ?? 0) + 1)
    mine.push({ id, author, discipline, key })
    stats.rankedMatches++
    if (chance(0.15)) {
      const target = pick(mine)
      const fix = target.discipline === 'mini_pong' ? { home: 3, away: 11 } : { winner: 'away', loser_remaining: null }
      await as(target.author, `select public.correct_ranked_match($1, $2)`, [target.id, fix])
      stats.rankedCorrections++
    }
    if (chance(0.05)) {
      const target = mine.splice(Math.floor(rng() * mine.length), 1)[0]
      await as(target.author, `select public.delete_ranked_match($1)`, [target.id])
      today.set(target.key, (today.get(target.key) ?? 1) - 1)
      stats.rankedDeletions++
    }
  }

  // Comptes et fiches modifiés après coup : l'Elo doit suivre (recalcul complet).
  const [someone, other] = [pick(accounts), pick(accounts)]
  await as(ADMIN, `select public.admin_set_account_status($1, 'disabled')`, [someone])
  await expectRefusal(
    as(other === someone ? ADMIN : other, `select public.record_ranked_match($1, 'darts', $2, $3, '{"winner":"home"}')`, [
      randomUUID(),
      other === someone ? accounts.find((a) => a !== someone) : other,
      someone,
    ]),
    'RANKED_PLAYER_INACTIVE',
    'match classé contre un compte désactivé',
  )
  await as(ADMIN, `select public.admin_set_account_status($1, 'active')`, [someone])
  const nameOnly = await su<{ id: string }>(`select id from public.players where profile_id is null order by id limit 3`)
  for (const { id } of nameOnly) {
    try {
      await as(ADMIN, `select public.admin_link_player_to_account($1, $2)`, [id, pick(accounts)])
      stats.eloMerges++
    } catch (e) {
      assert(String((e as Error).message).includes('MERGE_CONFLICT'), `rattachement : erreur inattendue ${(e as Error).message}`)
    }
  }
  await as(ADMIN, `select public.admin_delete_account($1)`, [pick(accounts.filter((a) => a !== someone))])

  for (const discipline of ['mini_pong', 'darts'] as const) {
    const events = await su<{
      source: 'tournament' | 'ranked'
      id: string
      played_at: string
      home_id: string
      away_id: string
      home_account: boolean
      away_account: boolean
      winner_id: string
    }>(
      `select * from (
         select 'tournament' as source, m.id, coalesce(m.result_first_at, m.updated_at) as played_at,
                m.home_player_id as home_id, m.away_player_id as away_id, m.winner_player_id as winner_id,
                hp.profile_id is not null as home_account, ap.profile_id is not null as away_account
         from public.matches m join public.tournaments t on t.id = m.tournament_id
         join public.players hp on hp.id = m.home_player_id join public.players ap on ap.id = m.away_player_id
         where t.discipline = $1 and m.status = 'played' and (hp.profile_id is not null or ap.profile_id is not null)
         union all
         select 'ranked', r.id, r.played_at, r.home_player_id, r.away_player_id, r.winner_player_id, true, true
         from public.ranked_matches r where r.discipline = $1
       ) e order by e.played_at, e.id`,
      [discipline],
    )
    const expected = replayElo(
      events.map(
        (e): EloEvent => ({
          id: e.id,
          source: e.source,
          playedAt: String(e.played_at),
          homeId: e.home_id,
          awayId: e.away_id,
          homeAccount: e.home_account,
          awayAccount: e.away_account,
          winnerId: e.winner_id,
        }),
      ),
    )
    const actual = await as<{ player_id: string; seq: number; match_id: string; rating_after: number; delta: number }>(
      ADMIN,
      `select player_id, seq, match_id, rating_after, delta from public.get_elo_history($1)`,
      [discipline],
    )
    const key = (r: { playerId?: string; player_id?: string; seq: number }) => `${r.playerId ?? r.player_id}#${r.seq}`
    const byKey = new Map(actual.map((r) => [key(r), r]))
    assert(actual.length === expected.length, `Elo ${discipline} : ${actual.length} lignes (attendu ${expected.length})`)
    for (const row of expected) {
      const got = byKey.get(key(row))
      assert(
        got && got.match_id === row.matchId && got.rating_after === row.ratingAfter && got.delta === row.delta,
        `Elo ${discipline} : écart pour ${key(row)} (base ${got?.rating_after}/${got?.delta}, attendu ${row.ratingAfter}/${row.delta})`,
      )
    }
    stats.eloRows += actual.length
  }
}

const startSeed = seed
let failures = 0
for (let i = 1; i <= TOURNAMENTS; i++) {
  try {
    const label = await playTournament(i)
    if (process.env.VERBOSE) console.log(`  ok — ${label}`)
  } catch (e) {
    failures++
    console.error(`  ÉCHEC — tournoi ${i} : ${(e as Error).message}`)
    if (failures >= 5) break
  }
}
try {
  await playRankedAndCheckElo()
} catch (e) {
  failures++
  console.error(`  ÉCHEC — Elo et matchs classés : ${(e as Error).message}`)
}
await client.end()
console.log(`  graine ${startSeed} · ${JSON.stringify(stats)}`)
if (failures) {
  console.error(`❌ ${failures} tournoi(s) en échec sur ${TOURNAMENTS}`)
  process.exit(1)
}
console.log(`✅ Simulation : ${stats.tournaments} tournois complets joués sans erreur`)
