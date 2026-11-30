import { useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router'
import { Notice, SecondaryButton } from '../../components/ui.tsx'
import { groupRights } from '../../lib/scores.ts'
import { prepareTournamentGame } from '../darts/launch.ts'
import { clearGroupResult, setGroupSchedule, submitGroupResult } from './api.ts'
import type { Viewer } from './MatchDialog.tsx'
import { groupRanking, qualificationStandings } from './qualification.ts'
import { ScheduleSection } from './ScheduleSection.tsx'
import { gameFormatLabel, type MatchGroup, type TournamentBundle } from './types.ts'

type Props = {
  bundle: TournamentBundle
  group: MatchGroup
  viewer: Viewer
  onClose: () => void
  onSaved: () => Promise<void>
}

const timeFormat = new Intl.DateTimeFormat('fr-FR', { hour: '2-digit', minute: '2-digit' })
const place = (rank: number) => (rank === 1 ? '1re place' : `${rank}e place`)

/**
 * Fiche d'une partie à plusieurs (maquettes retenues le 24/11 : fiche comme un match, saisie par
 * une liste par place) : joueurs, horaire et lieu, compteur, classement.
 */
export function GroupDialog({ bundle, group, viewer, onClose, onSaved }: Props) {
  const { tournament, players, authors } = bundle
  const name = (id: string | null) => (id ? (players.get(id)?.full_name ?? 'Joueur inconnu') : '—')
  const ids = group.players.map((p) => p.player_id)
  // Joueurs déclarés forfait : classés d'office derrière les autres, hors du compteur.
  const forfeitIds = group.players.filter((p) => p.forfeit).map((p) => p.player_id)
  const activeIds = ids.filter((id) => !forfeitIds.includes(id))
  const round = bundle.rounds.find((r) => r.id === group.round_id)
  const played = group.status === 'played'
  const ranking = groupRanking(group)
  const lossesOf = useMemo(
    () => new Map((qualificationStandings(bundle)?.rows ?? []).map((r) => [r.playerId, r.losses])),
    [bundle],
  )
  const [places, setPlaces] = useState<string[]>(() =>
    played ? ranking.filter((id) => !forfeitIds.includes(id)) : activeIds.map(() => ''),
  )
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const navigate = useNavigate()
  const rights = groupRights(
    ids,
    played && group.result_first_at
      ? { resultBy: group.result_by, resultByAdmin: group.result_by_admin, resultFirstAt: group.result_first_at }
      : null,
    viewer,
    tournament.status,
  )
  const nextPlayed = group.links.some((l) => bundle.matches.find((m) => m.id === l.next_match_id)?.status === 'played')
  const canEdit = rights.canEdit && !nextPlayed

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  async function run(action: () => Promise<void>) {
    setBusy(true)
    setError(null)
    try {
      await action()
      await onSaved()
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(false)
    }
  }

  function save() {
    // La dernière place (avant les forfaits) se déduit des autres.
    const filled = [...places]
    const missing = activeIds.filter((id) => !filled.includes(id))
    if (filled.filter(Boolean).length === activeIds.length - 1 && missing.length === 1)
      filled[filled.indexOf('')] = missing[0]
    if (filled.some((id) => !id) || new Set(filled).size !== activeIds.length) {
      return setError('Choisis un joueur différent pour chaque place.')
    }
    const full = [...filled, ...forfeitIds]
    const summary = full
      .map((id, i) => `${i + 1}. ${name(id)}${forfeitIds.includes(id) ? ' (forfait)' : ''}`)
      .join('\n')
    if (!window.confirm(`Enregistrer ce classement ?\n\n${summary}`)) return
    return run(() => submitGroupResult(group.id, full))
  }

  function clear() {
    if (!window.confirm('Effacer ce classement ? La partie redevient « à jouer ».')) return
    return run(() => clearGroupResult(group.id))
  }

  /** Partie au compteur : ordre de jeu tiré au sort, jouée jusqu'au bout. */
  function playWithCounter() {
    if (!round) return
    const ready = prepareTournamentGame({
      kind: 'group',
      tournamentId: tournament.id,
      tournamentName: tournament.name,
      label: `Partie ${group.label}`,
      groupId: group.id,
      start: round.dart_start === 501 ? 501 : 301,
      doubleOut: round.dart_double_out,
      players: activeIds.map((id) => ({ playerId: id, name: name(id) })),
    })
    if (ready) navigate('/compteur')
  }

  const author = group.result_by ? authors.get(group.result_by) : undefined
  const isDarts = tournament.discipline === 'darts'
  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-ink/40 sm:items-center sm:p-4"
      onClick={onClose}
      role="presentation"
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="group-dialog-title"
        className="max-h-[92vh] w-full max-w-md space-y-4 overflow-y-auto rounded-t-3xl bg-white p-5 border-t-4 border-black sm:border-2 sm:rounded-3xl"
        onClick={(e) => e.stopPropagation()}
      >
        <header className="flex items-start justify-between gap-3">
          <div>
            <h2 id="group-dialog-title" className="text-lg font-bold text-court">
              Partie {group.label}
            </h2>
            <p className="text-sm text-muted">
              {round ? `${gameFormatLabel(tournament.discipline, round)} · ` : ''}
              {group.qualifiers === 1 ? 'le premier va' : `les ${group.qualifiers} premiers vont`} au tableau final
            </p>
          </div>
          <SecondaryButton onClick={onClose} ariaLabel="Fermer">
            ✕
          </SecondaryButton>
        </header>

        <ol className="border-t-2 border-black">
          {(played ? ranking : ids).map((id) => {
            const rank = group.players.find((p) => p.player_id === id)?.rank ?? null
            const qualified = rank !== null && rank <= group.qualifiers
            const forfeit = forfeitIds.includes(id)
            return (
              <li
                key={id}
                className={`flex min-h-12 items-center justify-between gap-3 border-b border-black px-1 ${
                  id === viewer.playerId ? 'bg-ochre-tint font-bold' : ''
                }`}
              >
                <span className="flex min-w-0 items-center gap-2">
                  {rank !== null && <span className="w-6 shrink-0 font-display text-[20px] font-black">{rank}</span>}
                  <span className={`truncate ${qualified ? 'font-bold' : ''}`}>{name(id)}</span>
                </span>
                <span
                  className={`shrink-0 border px-1.5 py-0.5 text-[12px] font-semibold ${
                    forfeit && rank === null
                      ? 'border-dashed border-muted text-muted'
                      : rank !== null
                        ? qualified
                          ? 'border-black bg-black text-white'
                          : 'border-dashed border-muted text-muted'
                        : (lossesOf.get(id) ?? 0) > 0
                          ? 'border-ochre-text text-ochre-text'
                          : 'border-black'
                  }`}
                >
                  {forfeit && rank === null
                    ? 'Forfait'
                    : rank !== null
                      ? qualified
                        ? 'Qualifié'
                        : 'Éliminé'
                      : (lossesOf.get(id) ?? 0) > 0
                        ? 'Repêché'
                        : 'Gagnant du round 1'}
                </span>
              </li>
            )
          })}
        </ol>

        {played && (
          <p className="text-xs text-muted">
            Saisi {author ? `par ${author}` : ''}
            {group.result_by_admin ? ' (admin)' : ''}
            {group.result_at ? ` à ${timeFormat.format(new Date(group.result_at))}` : ''}
          </p>
        )}

        <ScheduleSection
          match={group}
          locations={bundle.locations}
          canEdit={
            viewer.isAdmin
              ? ['in_progress', 'finished'].includes(tournament.status)
              : rights.canEdit && !played && tournament.status === 'in_progress'
          }
          save={setGroupSchedule}
          onSaved={onSaved}
        />

        {!rights.canEdit && rights.reason && <Notice>{rights.reason}</Notice>}
        {rights.canEdit && nextPlayed && (
          <Notice>Un match du tableau a déjà été joué par un qualifié de cette partie : classement figé.</Notice>
        )}
        {error && <Notice tone="error">{error}</Notice>}

        {canEdit && isDarts && !played && activeIds.length >= 2 && (
          <div className="space-y-1">
            <button
              type="button"
              onClick={playWithCounter}
              disabled={busy}
              className="flex min-h-[52px] w-full items-center justify-center border-2 border-ochre bg-ochre px-4 text-[17px] font-semibold text-white hover:bg-ochre-text disabled:opacity-60"
            >
              Jouer au compteur
            </button>
            <p className="text-center text-xs text-muted">
              Ordre de jeu tiré au sort, partie jouée jusqu’au bout. Ou saisis le classement à la main :
            </p>
          </div>
        )}

        {canEdit && (
          <div className="space-y-3 border-t border-black pt-4">
            <h3 className="font-semibold">{played ? 'Corriger le classement' : 'Saisir le classement'}</h3>
            {rights.deadline && (
              <p className="text-xs text-muted">Correction possible jusqu’à {timeFormat.format(rights.deadline)}.</p>
            )}
            {activeIds.map((_, i) => (
              <label key={i} className="block space-y-1">
                <span className="text-sm font-semibold">{place(i + 1)}</span>
                <select
                  className="min-h-12 w-full border-2 border-black bg-white px-3 text-[16px]"
                  value={places[i]}
                  onChange={(e) => {
                    const value = e.target.value
                    setPlaces((current) => current.map((p, j) => (j === i ? value : p === value ? '' : p)))
                    setError(null)
                  }}
                >
                  <option value="">
                    {i === activeIds.length - 1 ? 'Le dernier, déduit des autres' : 'Choisis un joueur'}
                  </option>
                  {activeIds.map((id) => (
                    <option key={id} value={id}>
                      {name(id)}
                    </option>
                  ))}
                </select>
              </label>
            ))}
            {forfeitIds.map((id, i) => (
              <p key={id} className="text-sm">
                <span className="font-semibold">{place(activeIds.length + i + 1)}</span> : {name(id)} (forfait)
              </p>
            ))}
            <button
              type="button"
              onClick={save}
              disabled={busy}
              className="flex min-h-[52px] w-full items-center justify-center border-2 border-black bg-black px-4 text-[17px] font-semibold text-white disabled:opacity-60"
            >
              {busy ? 'Patiente…' : 'Enregistrer le classement'}
            </button>
            {played && viewer.isAdmin && (
              <SecondaryButton disabled={busy} onClick={clear}>
                Effacer le classement
              </SecondaryButton>
            )}
          </div>
        )}
      </div>
    </div>
  )
}
