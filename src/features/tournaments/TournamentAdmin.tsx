import { useEffect, useMemo, useState, type ReactNode } from 'react'
import { Notice, PrimaryButton, SecondaryButton } from '../../components/ui.tsx'
import { groupLayoutLabel, validateDrawConfig } from '../../lib/draw/plan.ts'
import {
  addEntry,
  addQualificationPlayers,
  computeDraw,
  createNextQualificationRound,
  deleteTournament,
  drawQualificationRepechage,
  drawConfigOf,
  forfeitPlayer,
  generateFinalPhase,
  generateQualificationFinal,
  launchTournament,
  listDisabledPlayersWithPendingMatches,
  removeEntry,
  replacePlayer,
  resetFinalPhase,
  resetTournament,
  setTournamentStatus,
  swapQualificationBye,
  swapQualificationPlayers,
  updateRoundFormat,
  updateTournament,
} from './api.ts'
import { sortRounds } from './display.ts'
import { PeoplePicker } from './PeoplePicker.tsx'
import {
  computeQualificationFinal,
  groupStageLayouts,
  qualificationMatches,
  qualificationRounds,
  qualificationStandings,
} from './qualification.ts'
import { computeFinalPhase } from './standings.ts'
import { swappablePlayers, swapPreview } from '../../lib/playerSwap.ts'
import { repechageDrawState } from '../../lib/repechage.ts'
import { lateEntryAlerts, lateEntryCountProblem, stageOutlook, type TournamentShape } from '../../lib/lateEntry.ts'
import { TournamentForm } from './TournamentForm.tsx'
import { NEXT_STAGE_LABELS, PAIRING_LABELS, type Round, type TournamentBundle, type TournamentStatus } from './types.ts'

type Props = {
  bundle: TournamentBundle
  reload: () => Promise<void>
  onDeleted: () => void
}

function Card({ title, children, id }: { title: string; children: ReactNode; id?: string }) {
  return (
    <section id={id} className="scroll-mt-4 space-y-3 bg-mist p-5">
      <h2 className="font-display text-[30px] leading-none font-extrabold">{title}</h2>
      {children}
    </section>
  )
}

/** Gestion d'un tournoi par l'admin : configuration, inscriptions, tirage, formats par tour, statut. */
export function TournamentAdmin({ bundle, reload, onDeleted }: Props) {
  const { tournament, entries, players, rounds, matches } = bundle
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [replacing, setReplacing] = useState<string>('')
  const [disabled, setDisabled] = useState<{ player_id: string; full_name: string; pending_matches: number }[]>([])

  const isDraft = tournament.status === 'draft'
  const isRunning = tournament.status === 'in_progress'

  // Comptes désactivés qui ont encore des matchs à jouer ici (relu à chaque rechargement du tournoi).
  useEffect(() => {
    if (!isRunning) return
    let cancelled = false
    listDisabledPlayersWithPendingMatches()
      .then((rows) => {
        if (!cancelled) setDisabled(rows.filter((r) => r.tournament_id === tournament.id))
      })
      .catch(() => {
        if (!cancelled) setDisabled([])
      })
    return () => {
      cancelled = true
    }
  }, [bundle, isRunning, tournament.id])
  const hasResults = matches.some((m) => ['played', 'walkover', 'cancelled'].includes(m.status))
  const enteredIds = new Set(entries.map((e) => e.player_id))
  const name = (id: string) => players.get(id)?.full_name ?? 'Joueur inconnu'
  const sortedEntries = [...entries].sort((a, b) => name(a.player_id).localeCompare(name(b.player_id), 'fr'))
  const configError = validateDrawConfig(drawConfigOf(tournament), entries.length)
  const hasPools = tournament.format === 'pools_knockout'
  const hasQualification = tournament.format === 'qualification_knockout'
  const finalRounds = rounds.filter((r) => r.bracket === 'main' || r.bracket === 'third_place' || r.bracket === 'consolation')
  const finalPhaseExists = finalRounds.length > 0
  const finalPhaseHasResults = matches.some(
    (m) => finalRounds.some((r) => r.id === m.round_id) && ['played', 'walkover', 'cancelled'].includes(m.status),
  )
  // Parties à plusieurs : répartitions possibles (la première est proposée), au choix de l'admin.
  const layouts = hasQualification && isRunning && !finalPhaseExists ? groupStageLayouts(bundle) : []
  const [layoutIndex, setLayoutIndex] = useState(0)
  const finalPhase = useMemo(
    () =>
      isRunning && !finalPhaseExists
        ? hasPools
          ? computeFinalPhase(bundle)
          : hasQualification
            ? computeQualificationFinal(bundle, layoutIndex)
            : null
        : null,
    [bundle, isRunning, finalPhaseExists, hasPools, hasQualification, layoutIndex],
  )
  const firstPhase = hasQualification ? 'qualification' : 'poule'

  function generate() {
    if (!finalPhase?.ok) return
    const notes = finalPhase.draw.notes.length ? `\n\nÀ noter :\n• ${finalPhase.draw.notes.join('\n• ')}` : ''
    const placement = hasQualification
      ? NEXT_STAGE_LABELS[tournament.qualification_next_stage ?? 'preliminary'].toLowerCase()
      : tournament.qualifier_placement === 'classic'
        ? 'croisement classique'
        : 'tirage au sort'
    if (
      !window.confirm(
        `Générer la phase finale (${placement}) ? Les résultats de ${firstPhase} seront figés tant qu'elle existe.${notes}`,
      )
    )
      return
    void run(
      () => (hasQualification ? generateQualificationFinal : generateFinalPhase)(tournament.id, finalPhase.draw),
      `Phase finale générée : voir l’onglet « ${hasQualification ? 'Tableau' : 'Phase finale'} ».`,
    )
  }

  // Qualification : exempts encore modifiables (l'exempté n'a pas joué depuis) et joueurs éligibles.
  const standings = hasQualification ? qualificationStandings(bundle) : null
  const recordOf = new Map((standings?.rows ?? []).map((r) => [r.playerId, r]))
  const qRounds = qualificationRounds(bundle)
  const qMatches = qualificationMatches(bundle)
  const roundNumberOf = new Map(qRounds.map((r) => [r.id, r.round_number]))
  const swappableByes = qMatches
    .filter((m) => m.status === 'bye' && m.home_player_id)
    .filter((bye) => {
      const n = roundNumberOf.get(bye.round_id) ?? 0
      return !qMatches.some(
        (m) => (roundNumberOf.get(m.round_id) ?? 0) > n && [m.home_player_id, m.away_player_id].includes(bye.home_player_id),
      )
    })
    .map((bye) => {
      const holder = recordOf.get(bye.home_player_id as string)
      const candidates = qMatches
        .filter((m) => m.round_id === bye.round_id && m.status === 'pending')
        .flatMap((m) => [m.home_player_id, m.away_player_id])
        .filter((id): id is string => {
          const r = id ? recordOf.get(id) : undefined
          return Boolean(r && holder && r.wins === holder.wins - 1 && r.losses === holder.losses)
        })
      return { bye, candidates, roundName: qRounds.find((r) => r.id === bye.round_id)?.name ?? '' }
    })
    .filter((b) => b.candidates.length > 0)
  const [byeChoice, setByeChoice] = useState<Record<string, string>>({})

  // Repêchage tiré pendant le round 1 (demande du 15/12/2026) : 1 victoire / 2 défaites, hors « au fil de l'eau ».
  const repechage =
    hasQualification && isRunning && !finalPhaseExists
      ? repechageDrawState({
          wins: tournament.qualification_wins,
          losses: tournament.qualification_losses,
          pairing: tournament.qualification_pairing,
          matches: qMatches.map((m) => ({
            round: roundNumberOf.get(m.round_id) ?? 0,
            status: m.status,
            loserNextMatchId: m.loser_next_match_id,
          })),
        })
      : ({ kind: 'hidden' } as const)
  // Case exempte du repêchage tiré, déjà attribuée : un ajout de joueurs au round 1 la transforme en match.
  const repechageByeHolder =
    repechage.kind === 'drawn'
      ? (qMatches.find((m) => (roundNumberOf.get(m.round_id) ?? 0) === 2 && m.status === 'bye')?.home_player_id ?? null)
      : null

  function confirmRepechage() {
    if (repechage.kind !== 'available') return
    const pending = repechage.matches - (repechage.bye ? 1 : 0)
    const lines = [
      `${pending} match${pending > 1 ? 's' : ''} de repêchage${repechage.bye ? ' et une case exempte (le perdant qui y arrive est qualifié d’office)' : ''}.`,
      'Chaque match du round 1 reçoit une case « perdant de ce match », tirée au sort.',
      repechage.losersKnown > 0
        ? `${repechage.losersKnown} perdant${repechage.losersKnown > 1 ? 's' : ''} déjà connu${repechage.losersKnown > 1 ? 's' : ''} placé${repechage.losersKnown > 1 ? 's' : ''} tout de suite.`
        : null,
      'Le tirage est définitif (refaire le tirage du tournoi le remet à zéro).',
    ].filter(Boolean)
    if (!window.confirm(`Tirer le repêchage maintenant ?\n\n• ${lines.join('\n• ')}`)) return
    void run(async () => {
      const count = await drawQualificationRepechage(tournament.id)
      setMessage(`Repêchage tiré : ${count} match${count > 1 ? 's' : ''} (exempt compris), visibles dans l’onglet « Qualification ».`)
    })
  }

  // Ajout de joueurs pendant le round 1 (doc 09) : tant qu'un match du round 1 reste à jouer.
  const [lateAdds, setLateAdds] = useState<{ id: string; label: string }[]>([])
  const round1 = qRounds.find((r) => r.round_number === 1)
  const lateEntryOpen =
    hasQualification &&
    isRunning &&
    !finalPhaseExists &&
    Boolean(round1 && qMatches.some((m) => m.round_id === round1.id && m.status === 'pending'))
  const round1Bye = round1 ? qMatches.find((m) => m.round_id === round1.id && m.status === 'bye') : undefined
  const lateProblem = lateEntryCountProblem(lateAdds.length, Boolean(round1Bye))
  const lateAlerts = useMemo(() => {
    if (!lateEntryOpen || lateAdds.length === 0) return []
    const shape = (players: number): TournamentShape => ({
      players,
      wins: tournament.qualification_wins ?? 1,
      losses: tournament.qualification_losses ?? 2,
      stage: tournament.qualification_next_stage ?? 'preliminary',
      groupSize: tournament.group_size,
      groupQualifiers: tournament.group_qualifiers,
    })
    return lateEntryAlerts(
      stageOutlook(shape(entries.length)),
      stageOutlook(shape(entries.length + lateAdds.length)),
      tournament.qualification_next_stage ?? 'preliminary',
    )
  }, [lateEntryOpen, lateAdds.length, entries.length, tournament])

  // Échange de deux joueurs du round 1 qui n'ont pas encore joué (match à jouer ou exempté).
  const [swapA, setSwapA] = useState('')
  const [swapB, setSwapB] = useState('')
  const round1Matches = round1 ? qMatches.filter((m) => m.round_id === round1.id) : []
  const swapChoices =
    hasQualification && isRunning && !finalPhaseExists
      ? swappablePlayers(round1Matches).sort((a, b) => name(a).localeCompare(name(b), 'fr'))
      : []
  const swapOpen = round1Matches.filter((m) => m.status === 'pending' || m.status === 'bye').length >= 2
  const swapResult = swapA && swapB ? swapPreview(round1Matches, swapA, swapB) : null
  const facing = (player: string, opponent: string | null) =>
    opponent ? `${name(player)} affrontera ${name(opponent)}` : `${name(player)} sera exempté`

  function confirmSwap() {
    if (!swapResult?.ok) return
    const changes = `${facing(swapA, swapResult.opponentOfA)}.\n${facing(swapB, swapResult.opponentOfB)}.`
    const text = `Échanger ${name(swapA)} et ${name(swapB)} au round 1 ?\n\n${changes}\n\nHoraires et lieux restent attachés aux matchs. Les joueurs dont l’adversaire change seront notifiés.`
    if (!window.confirm(text)) return
    const done = `${name(swapA)} et ${name(swapB)} échangés.`
    void run(async () => {
      await swapQualificationPlayers(tournament.id, swapA, swapB)
      setSwapA('')
      setSwapB('')
    }, done)
  }

  function confirmLateAdds() {
    if (lateProblem || lateAdds.length === 0) return
    const names = lateAdds.map((p) => p.label).join(', ')
    const pairing = round1Bye
      ? `${lateAdds.length === 1 ? names : 'Le 1er tiré au sort'} affrontera ${name(round1Bye.home_player_id as string)}, qui n’est plus exempté (il sera notifié)${lateAdds.length > 1 ? ' ; les autres s’affronteront entre eux' : ''}.`
      : 'Les joueurs ajoutés s’affronteront entre eux (tirage au sort).'
    const repechageNote =
      repechage.kind === 'drawn'
        ? `\n\nRepêchage déjà tiré : les nouveaux matchs y reçoivent leur case${
            repechageByeHolder
              ? ` ; ${name(repechageByeHolder)} perd son exemption au repêchage (il sera notifié)`
              : ''
          }.`
        : ''
    const warnings = lateAlerts.map((a) => `${a.level === 'info' ? '' : 'Attention : '}${a.text}`).join('\n• ')
    if (!window.confirm(`Ajouter ${names} au round 1 ?\n\n${pairing}${repechageNote}\n\n• ${warnings}`)) return
    void run(async () => {
      const created = await addQualificationPlayers(
        tournament.id,
        lateAdds.map((p) => p.id),
      )
      setLateAdds([])
      setMessage(`${lateAdds.length} joueur${lateAdds.length > 1 ? 's' : ''} ajouté${lateAdds.length > 1 ? 's' : ''} : ${created} match${created > 1 ? 's' : ''} au round 1.`)
    })
  }

  async function run(action: () => Promise<void>, success?: string) {
    setBusy(true)
    setError(null)
    setMessage(null)
    try {
      await action()
      if (success) setMessage(success)
      await reload()
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(false)
    }
  }

  function draw(again: boolean) {
    let result: ReturnType<typeof computeDraw>
    try {
      result = computeDraw(bundle)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      return
    }
    const intro = again
      ? 'Refaire le tirage ? Tout le tableau actuel sera remplacé par un nouveau tirage au sort.'
      : `Lancer « ${tournament.name} » avec ${entries.length} joueurs ? Le tirage au sort va être effectué et le tournoi deviendra visible de tous.`
    const notes = result.notes.length ? `\n\nÀ noter :\n• ${result.notes.join('\n• ')}` : ''
    if (!window.confirm(intro + notes)) return
    void run(
      () => launchTournament(tournament.id, result),
      again ? 'Nouveau tirage effectué.' : 'Tournoi lancé ! Le tirage est visible dans les onglets.',
    )
  }

  function changeStatus(status: TournamentStatus, confirmText: string, success: string) {
    if (!window.confirm(confirmText)) return
    void run(() => setTournamentStatus(tournament.id, status), success)
  }

  return (
    <div className="space-y-4">
      {error && <Notice tone="error">{error}</Notice>}
      {message && <Notice tone="success">{message}</Notice>}

      {isDraft && (
        <Card title={`Joueurs inscrits (${entries.length})`}>
          {sortedEntries.length === 0 ? (
            <p className="text-sm text-muted">Aucun joueur pour le moment.</p>
          ) : (
            <ul className="flex flex-wrap gap-2">
              {sortedEntries.map((e) => (
                <li key={e.player_id} className="flex items-center gap-2 rounded-full bg-mist py-1 pr-1 pl-3 text-sm">
                  {name(e.player_id)}
                  {!players.get(e.player_id)?.profile_id && <span className="text-xs text-muted">(nom seul)</span>}
                  <SecondaryButton
                    danger
                    ariaLabel={`Désinscrire ${name(e.player_id)}`}
                    disabled={busy}
                    onClick={() => run(() => removeEntry(tournament.id, e.player_id))}
                  >
                    ✕
                  </SecondaryButton>
                </li>
              ))}
            </ul>
          )}
          <h3 className="text-sm font-semibold">Ajouter un joueur</h3>
          <PeoplePicker
            excludedPlayerIds={enteredIds}
            actionLabel="Inscrire"
            onPick={async (playerId) => {
              await addEntry(tournament.id, playerId)
              await reload()
            }}
          />
        </Card>
      )}

      {isDraft && (
        <Card title="Lancement">
          <p className="text-sm text-muted">
            Le tirage au sort place les joueurs (exempts, poules, domicile/extérieur). Tant qu'aucun match n'est joué, tu
            pourras refaire le tirage ou revenir en brouillon.
          </p>
          {configError ? (
            <Notice>{configError}</Notice>
          ) : (
            <PrimaryButton type="button" busy={busy} onClick={() => draw(false)}>
              Lancer le tournoi ({entries.length} joueurs)
            </PrimaryButton>
          )}
        </Card>
      )}

      {!isDraft && rounds.length > 0 && (
        <Card title="Format de jeu par tour">
          <ul className="divide-y divide-black">
            {sortRounds(rounds).map((round) => {
              const update = (change: Partial<Pick<Round, 'sets_to_win' | 'dart_start' | 'dart_double_out'>>) =>
                run(() =>
                  updateRoundFormat(round.id, {
                    sets_to_win: round.sets_to_win,
                    dart_start: round.dart_start,
                    dart_double_out: round.dart_double_out,
                    ...change,
                  }),
                )
              const legsLabel = (n: number) =>
                tournament.discipline === 'darts'
                  ? n === 1
                    ? '1 manche gagnante'
                    : `${n} manches gagnantes`
                  : n === 1
                    ? '1 set gagnant'
                    : `${n} sets gagnants`
              // Verrouillé dès qu'un match du tour est joué (score ou forfait) : règle appliquée aussi par la base.
              const locked = matches.some((m) => m.round_id === round.id && ['played', 'walkover'].includes(m.status))
              return (
                <li key={round.id} className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1.5 py-2">
                  <span className="text-sm">
                    {round.name}
                    {locked && <span className="block text-xs text-muted">Figé : un match de ce tour est joué.</span>}
                  </span>
                  <span className="flex flex-wrap items-center gap-2">
                    {tournament.discipline === 'darts' && (
                      <select
                        aria-label={`Départ — ${round.name}`}
                        className="rounded-lg border border-black px-2 py-1.5 text-sm"
                        value={round.dart_start}
                        disabled={busy || locked}
                        onChange={(e) => update({ dart_start: Number(e.target.value) })}
                      >
                        {[301, 501].map((n) => (
                          <option key={n} value={n}>
                            {n}
                          </option>
                        ))}
                      </select>
                    )}
                    <select
                      aria-label={`${tournament.discipline === 'darts' ? 'Manches' : 'Sets'} — ${round.name}`}
                      className="rounded-lg border border-black px-2 py-1.5 text-sm"
                      value={round.sets_to_win}
                      disabled={busy || locked}
                      onChange={(e) => update({ sets_to_win: Number(e.target.value) })}
                    >
                      {[1, 2, 3].map((n) => (
                        <option key={n} value={n}>
                          {legsLabel(n)}
                        </option>
                      ))}
                    </select>
                    {tournament.discipline === 'darts' && (
                      <label className="flex items-center gap-1.5 text-sm">
                        <input
                          type="checkbox"
                          className="h-4 w-4 accent-court"
                          checked={round.dart_double_out}
                          disabled={busy || locked}
                          onChange={(e) => update({ dart_double_out: e.target.checked })}
                        />
                        Sortie double
                      </label>
                    )}
                  </span>
                </li>
              )
            })}
          </ul>
          {(hasPools || hasQualification) && !finalPhaseExists && (
            <p className="text-xs text-muted">Les tours de la phase finale apparaîtront ici une fois celle-ci générée.</p>
          )}
        </Card>
      )}

      {hasQualification && isRunning && !finalPhaseExists && (
        <Card title="Qualification">
          <p className="text-sm text-muted">
            {tournament.qualification_wins} victoire{(tournament.qualification_wins ?? 1) > 1 ? 's' : ''} pour se
            qualifier, {tournament.qualification_losses} défaite{(tournament.qualification_losses ?? 1) > 1 ? 's' : ''}{' '}
            pour être éliminé. Création des matchs : {PAIRING_LABELS[tournament.qualification_pairing ?? 'continuous'].toLowerCase()}.
          </p>
          {tournament.qualification_pairing === 'manual' && repechage.kind !== 'drawn' && (
            <PrimaryButton
              type="button"
              busy={busy}
              onClick={() =>
                void run(async () => {
                  const count = await createNextQualificationRound(tournament.id)
                  setMessage(`Round suivant créé : ${count} match${count > 1 ? 's' : ''} (exempts compris).`)
                })
              }
            >
              Créer le round suivant
            </PrimaryButton>
          )}
          {repechage.kind === 'available' && (
            <div className="space-y-3 border-t border-black pt-3">
              <h3 className="text-[15px] font-semibold">Tirer le repêchage maintenant</h3>
              <p className="text-sm text-muted">
                Sans attendre la fin du round 1 : chaque match du round 1 reçoit une case « perdant de ce match » au
                repêchage, tirée au sort (pas de revanche possible). Les joueurs savent tout de suite qui ils
                affronteront s’ils perdent, et les horaires du repêchage peuvent être fixés d’avance.
              </p>
              <p className="text-sm">
                {repechage.matches - (repechage.bye ? 1 : 0)} match
                {repechage.matches - (repechage.bye ? 1 : 0) > 1 ? 's' : ''} de repêchage
                {repechage.bye ? ' + une case exempte' : ''}
                {repechage.losersKnown > 0
                  ? ` ; ${repechage.losersKnown} perdant${repechage.losersKnown > 1 ? 's' : ''} déjà connu${repechage.losersKnown > 1 ? 's' : ''}`
                  : ''}
                .
              </p>
              <PrimaryButton type="button" busy={busy} onClick={confirmRepechage}>
                Tirer le repêchage
              </PrimaryButton>
            </div>
          )}
          {repechage.kind === 'drawn' && (
            <p className="text-sm text-muted">
              Repêchage tiré : les perdants du round 1 arrivent dans leurs cases au fil des résultats (onglet
              « Qualification »).
            </p>
          )}
          {swappableByes.length > 0 && (
            <div className="space-y-3">
              <h3 className="text-[15px] font-semibold">Changer l’exempté</h3>
              <p className="text-sm text-muted">
                L’exempt est tiré au sort. Tu peux le donner à un autre joueur de même bilan dont le match du round n’est
                pas encore joué (par exemple un volontaire) : l’ancien exempté prend sa place dans ce match.
              </p>
              {swappableByes.map(({ bye, candidates, roundName }) => (
                <div key={bye.id} className="flex flex-col gap-2 sm:flex-row sm:items-center">
                  <span className="text-sm">
                    {roundName} : <span className="font-semibold">{name(bye.home_player_id as string)}</span>
                  </span>
                  <select
                    aria-label={`Nouvel exempté — ${roundName}`}
                    className="min-h-11 border-2 border-black bg-white px-2 text-[15px]"
                    value={byeChoice[bye.id] ?? ''}
                    onChange={(e) => setByeChoice((c) => ({ ...c, [bye.id]: e.target.value }))}
                  >
                    <option value="">Choisis le nouvel exempté</option>
                    {candidates.map((id) => (
                      <option key={id} value={id}>
                        {name(id)}
                      </option>
                    ))}
                  </select>
                  <SecondaryButton
                    disabled={busy || !byeChoice[bye.id]}
                    onClick={() => {
                      const target = byeChoice[bye.id]
                      if (!target) return
                      if (!window.confirm(`Donner l’exemption à ${name(target)} ? ${name(bye.home_player_id as string)} jouera son match à sa place.`))
                        return
                      void run(() => swapQualificationBye(bye.id, target), `Exemption donnée à ${name(target)}.`)
                    }}
                  >
                    Donner l’exemption
                  </SecondaryButton>
                </div>
              ))}
            </div>
          )}
          {swapOpen && swapChoices.length >= 2 && (
            <div className="space-y-3 border-t border-black pt-3">
              <h3 className="text-[15px] font-semibold">Échanger deux joueurs</h3>
              <p className="text-sm text-muted">
                Possible tant que les deux joueurs n’ont pas joué leur premier match (match du round 1 à jouer, ou
                exempté) : chacun prend la place de l’autre. Les joueurs dont l’adversaire change sont notifiés.
              </p>
              <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
                {(
                  [
                    ['1er joueur', swapA, setSwapA, swapB],
                    ['2e joueur', swapB, setSwapB, swapA],
                  ] as const
                ).map(([label, value, setValue, other]) => (
                  <select
                    key={label}
                    aria-label={`Échange — ${label}`}
                    className="min-h-11 border-2 border-black bg-white px-2 text-[15px] sm:flex-1"
                    value={value}
                    onChange={(e) => setValue(e.target.value)}
                  >
                    <option value="">{`Choisis le ${label}`}</option>
                    {swapChoices
                      .filter((id) => id !== other)
                      .map((id) => (
                        <option key={id} value={id}>
                          {name(id)}
                          {round1Bye?.home_player_id === id ? ' (exempté)' : ''}
                        </option>
                      ))}
                  </select>
                ))}
              </div>
              {swapResult &&
                (swapResult.ok ? (
                  <ul className="list-disc space-y-1 pl-5 text-sm text-muted">
                    <li>{facing(swapA, swapResult.opponentOfA)}.</li>
                    <li>{facing(swapB, swapResult.opponentOfB)}.</li>
                  </ul>
                ) : (
                  <Notice>{swapResult.problem}</Notice>
                ))}
              <SecondaryButton disabled={busy || !swapResult?.ok} onClick={confirmSwap}>
                Échanger
              </SecondaryButton>
            </div>
          )}
          {lateEntryOpen && (
            <div className="space-y-3 border-t border-black pt-3">
              <h3 className="text-[15px] font-semibold">Ajouter des joueurs</h3>
              <p className="text-sm text-muted">
                Possible tant qu’un match du round 1 reste à jouer.{' '}
                {round1Bye ? (
                  <>
                    <span className="font-semibold text-black">{name(round1Bye.home_player_id as string)}</span> est exempté :
                    ajoute un nombre impair de joueurs. Le 1er (tiré au sort) l’affronte, les autres s’affrontent entre eux.
                  </>
                ) : (
                  <>Pas d’exempté : ajoute un nombre pair de joueurs, ils s’affrontent entre eux (tirage au sort).</>
                )}
              </p>
              {lateAdds.length > 0 && (
                <ul className="flex flex-wrap gap-2">
                  {lateAdds.map((p) => (
                    <li key={p.id} className="flex items-center gap-2 bg-white py-1 pr-1 pl-3 text-sm">
                      {p.label}
                      <SecondaryButton
                        danger
                        ariaLabel={`Retirer ${p.label}`}
                        disabled={busy}
                        onClick={() => setLateAdds((list) => list.filter((x) => x.id !== p.id))}
                      >
                        ✕
                      </SecondaryButton>
                    </li>
                  ))}
                </ul>
              )}
              <PeoplePicker
                excludedPlayerIds={new Set([...enteredIds, ...lateAdds.map((p) => p.id)])}
                actionLabel="Choisir"
                onPick={async (playerId, label) => {
                  setLateAdds((list) => (list.some((p) => p.id === playerId) ? list : [...list, { id: playerId, label }]))
                }}
              />
              {lateAdds.length > 0 && (
                <>
                  {lateProblem && <Notice>{lateProblem}</Notice>}
                  {lateAlerts
                    .filter((a) => a.level !== 'info')
                    .map((a) => (
                      <Notice key={a.text} tone={a.level === 'strong' ? 'error' : 'info'}>
                        {a.text}
                      </Notice>
                    ))}
                  <ul className="list-disc space-y-1 pl-5 text-sm text-muted">
                    {lateAlerts
                      .filter((a) => a.level === 'info')
                      .map((a) => (
                        <li key={a.text}>{a.text}</li>
                      ))}
                  </ul>
                  <PrimaryButton type="button" busy={busy} disabled={Boolean(lateProblem)} onClick={confirmLateAdds}>
                    Ajouter {lateAdds.length} joueur{lateAdds.length > 1 ? 's' : ''}
                  </PrimaryButton>
                </>
              )}
            </div>
          )}
        </Card>
      )}

      {(hasPools || hasQualification) && isRunning && (
        <Card title="Phase finale">
          {finalPhaseExists ? (
            <>
              <p className="text-sm text-muted">
                Phase finale générée. Les résultats {hasQualification ? 'de qualification' : 'et départages de poule'} sont
                figés.
              </p>
              {finalPhaseHasResults ? (
                <p className="text-sm text-muted">Un match de la phase finale est joué : elle ne peut plus être annulée.</p>
              ) : (
                <SecondaryButton
                  disabled={busy}
                  onClick={() => {
                    if (
                      window.confirm(
                        `Annuler la phase finale ? Le tableau sera effacé et ${hasQualification ? 'la qualification redeviendra modifiable' : 'les poules redeviendront modifiables'}. Tu pourras la générer à nouveau.`,
                      )
                    )
                      void run(() => resetFinalPhase(tournament.id), 'Phase finale annulée.')
                  }}
                >
                  Annuler la phase finale
                </SecondaryButton>
              )}
            </>
          ) : finalPhase?.ok ? (
            <>
              {hasQualification ? (
                <>
                  <p className="text-sm text-muted">
                    Qualification terminée : {qualificationStandings(bundle)?.qualified.length ?? 0} qualifiés. Étape
                    avant le tableau : {NEXT_STAGE_LABELS[tournament.qualification_next_stage ?? 'preliminary'].toLowerCase()}.
                  </p>
                  {layouts.length > 0 && (
                    <label className="block space-y-1">
                      <span className="text-sm font-semibold">Répartition des qualifiés</span>
                      <select
                        className="min-h-11 w-full border-2 border-black bg-white px-2 text-[15px]"
                        value={layoutIndex}
                        onChange={(e) => setLayoutIndex(Number(e.target.value))}
                      >
                        {layouts.slice(0, 6).map((layout, i) => (
                          <option key={i} value={i}>
                            {groupLayoutLabel(layout)} → {layout.toBracket} au tableau
                            {layout.byes ? `, ${layout.byes} exempt${layout.byes > 1 ? 's' : ''}` : ''}
                            {i === 0 ? ' (proposée)' : ''}
                          </option>
                        ))}
                      </select>
                      <span className="block text-xs text-muted">
                        Proposée : le tableau le plus complet (le moins d’exempts), puis le moins de qualifiés directs.
                        Composition des parties et qualifiés directs tirés au sort à la génération.
                      </span>
                    </label>
                  )}
                </>
              ) : (
                <p className="text-sm text-muted">
                  Toutes les poules sont terminées et départagées. Placement des qualifiés :{' '}
                  {tournament.qualifier_placement === 'classic' ? 'croisement classique' : 'tirage au sort'} (modifiable
                  dans « Nom et description » avant de générer).
                </p>
              )}
              <PrimaryButton type="button" busy={busy} onClick={generate}>
                Générer la phase finale
              </PrimaryButton>
            </>
          ) : (
            <>
              <p className="text-sm text-muted">Avant de pouvoir générer la phase finale :</p>
              <ul className="list-disc space-y-1 pl-5 text-sm text-muted">
                {(finalPhase && !finalPhase.ok ? finalPhase.problems : []).map((p) => (
                  <li key={p}>{p}</li>
                ))}
              </ul>
            </>
          )}
        </Card>
      )}

      {isRunning && disabled.length > 0 && (
        <Card title="Comptes désactivés ou supprimés">
          <p className="text-sm text-muted">
            Ces joueurs ont un compte désactivé ou supprimé mais encore des matchs à jouer. Remplace-les, ou déclare-les forfait sur
            tous leurs matchs non joués.
          </p>
          <ul className="divide-y divide-black">
            {disabled.map((d) => (
              <li key={d.player_id} className="flex flex-col gap-2 py-2 sm:flex-row sm:items-center sm:justify-between">
                <span className="text-sm">
                  <span className="font-semibold">{d.full_name}</span> · {d.pending_matches} match
                  {d.pending_matches > 1 ? 's' : ''} à jouer
                </span>
                <div className="flex flex-wrap gap-2">
                  <SecondaryButton
                    disabled={busy}
                    onClick={() => {
                      setReplacing(d.player_id)
                      document.getElementById('remplacer-un-joueur')?.scrollIntoView({ behavior: 'smooth' })
                    }}
                  >
                    Remplacer
                  </SecondaryButton>
                  <SecondaryButton
                    danger
                    disabled={busy}
                    onClick={() => {
                      if (
                        window.confirm(
                          `Déclarer ${d.full_name} forfait sur tous ses matchs non joués ? Ses adversaires seront qualifiés ; dans une partie à plusieurs, il sera classé dernier.`,
                        )
                      )
                        void run(async () => {
                          const count = await forfeitPlayer(tournament.id, d.player_id)
                          setMessage(`${d.full_name} : forfait sur ${count} match${count > 1 ? 's' : ''}.`)
                        })
                    }}
                  >
                    Déclarer forfait
                  </SecondaryButton>
                </div>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {isRunning && (
        <Card title="Remplacer un joueur" id="remplacer-un-joueur">
          <p className="text-sm text-muted">
            Le remplaçant reprend la place du joueur dans tous ses matchs non joués. Les matchs déjà joués restent au nom
            de l'ancien joueur.
            {hasQualification && !finalPhaseExists
              ? ' Pendant la qualification, seulement pour un joueur sans résultat (sinon, déclare-le forfait).'
              : ''}
          </p>
          <select
            aria-label="Joueur à remplacer"
            className="w-full rounded-xl border border-black px-3 py-2.5 text-base"
            value={replacing}
            onChange={(e) => setReplacing(e.target.value)}
          >
            <option value="">— Choisis le joueur à remplacer —</option>
            {sortedEntries.map((e) => (
              <option key={e.player_id} value={e.player_id}>
                {name(e.player_id)}
              </option>
            ))}
          </select>
          {replacing && (
            <PeoplePicker
              excludedPlayerIds={enteredIds}
              actionLabel="Remplacer"
              confirmPick={(label) =>
                window.confirm(`Remplacer ${name(replacing)} par ${label} dans ses matchs non joués ?`)
              }
              onPick={async (playerId, newName) => {
                const old = name(replacing)
                await replacePlayer(tournament.id, replacing, playerId)
                setReplacing('')
                setMessage(`${old} remplacé par ${newName}.`)
                await reload()
              }}
            />
          )}
        </Card>
      )}

      {isRunning && (
        <Card title="Tirage">
          {hasResults ? (
            <p className="text-sm text-muted">Des matchs ont été joués : le tirage ne peut plus être refait.</p>
          ) : (
            <>
              <p className="text-sm text-muted">
                Aucun match n'est encore joué. Pour ajouter ou retirer des joueurs, reviens en brouillon puis relance.
              </p>
              <div className="flex flex-wrap gap-2">
                <SecondaryButton disabled={busy} onClick={() => draw(true)}>
                  Refaire le tirage
                </SecondaryButton>
                <SecondaryButton
                  disabled={busy}
                  onClick={() => {
                    if (window.confirm('Revenir en brouillon ? Le tirage sera effacé et le tournoi masqué aux joueurs.'))
                      void run(() => resetTournament(tournament.id), 'Tournoi revenu en brouillon.')
                  }}
                >
                  Revenir en brouillon
                </SecondaryButton>
              </div>
            </>
          )}
        </Card>
      )}

      <Card title={isDraft ? 'Configuration' : 'Nom et description'}>
        <TournamentForm
          key={tournament.id + tournament.status}
          initial={tournament}
          structureLocked={!isDraft}
          submitLabel="Enregistrer"
          onSubmit={async (input) => {
            await updateTournament(tournament.id, input, !isDraft)
            setMessage('Modifications enregistrées.')
            await reload()
          }}
        />
      </Card>

      <Card title="Statut et suppression">
        <div className="flex flex-wrap gap-2">
          {tournament.status === 'in_progress' && (
            <SecondaryButton
              disabled={busy}
              onClick={() => changeStatus('finished', 'Clôturer le tournoi ?', 'Tournoi terminé.')}
            >
              Clôturer
            </SecondaryButton>
          )}
          {tournament.status === 'finished' && (
            <>
              <SecondaryButton disabled={busy} onClick={() => changeStatus('in_progress', 'Rouvrir le tournoi ?', 'Tournoi rouvert.')}>
                Rouvrir
              </SecondaryButton>
              <SecondaryButton
                disabled={busy}
                onClick={() => changeStatus('archived', 'Archiver le tournoi ? Il restera consultable.', 'Tournoi archivé.')}
              >
                Archiver
              </SecondaryButton>
            </>
          )}
          {tournament.status === 'archived' && (
            <SecondaryButton disabled={busy} onClick={() => changeStatus('finished', 'Désarchiver le tournoi ?', 'Tournoi désarchivé.')}>
              Désarchiver
            </SecondaryButton>
          )}
          <SecondaryButton
            danger
            disabled={busy}
            onClick={() => {
              if (!window.confirm(`Supprimer définitivement « ${tournament.name} » et tous ses matchs ? C'est irréversible.`)) return
              setBusy(true)
              deleteTournament(tournament.id)
                .then(onDeleted)
                .catch((e: unknown) => {
                  setError(e instanceof Error ? e.message : String(e))
                  setBusy(false)
                })
            }}
          >
            Supprimer le tournoi
          </SecondaryButton>
        </div>
      </Card>
    </div>
  )
}
