import { formatSchedule } from '../../lib/schedule.ts'
import { groupRanking } from './qualification.ts'
import type { TournamentBundle } from './types.ts'

type Props = {
  bundle: TournamentBundle
  highlightPlayerId?: string | null
  onOpenGroup?: (groupId: string) => void
}

/**
 * Onglet « Parties » (format à qualification, étape parties à plusieurs) : une carte par partie
 * (joueurs, classement une fois jouée, horaire), puis les qualifiés directs.
 */
export function GroupsView({ bundle, highlightPlayerId, onOpenGroup }: Props) {
  const { players, locations } = bundle
  const groups = [...(bundle.groups ?? [])].sort((a, b) => a.position - b.position)
  if (groups.length === 0) return null
  const name = (id: string) => players.get(id)?.full_name ?? 'Joueur inconnu'
  const inGroups = new Set(groups.flatMap((g) => g.players.map((p) => p.player_id)))
  const firstMain = bundle.rounds.find((r) => r.bracket === 'main' && r.round_number === 1)
  const directs = bundle.matches
    .filter((m) => m.round_id === firstMain?.id)
    .flatMap((m) => [m.home_player_id, m.away_player_id])
    .filter((id): id is string => Boolean(id) && !inGroups.has(id as string))
  const playedCount = groups.filter((g) => g.status === 'played').length

  return (
    <div className="space-y-4">
      <p className="text-[15px] leading-snug">
        Une manche jouée jusqu’au bout ; les premiers de chaque partie vont au tableau final.{' '}
        <span className="text-muted">
          {playedCount} partie{playedCount > 1 ? 's' : ''} jouée{playedCount > 1 ? 's' : ''} sur {groups.length}.
        </span>
      </p>
      <ul className="grid gap-4 sm:grid-cols-2">
        {groups.map((group) => {
          const mine = Boolean(highlightPlayerId && group.players.some((p) => p.player_id === highlightPlayerId))
          const ranking = groupRanking(group)
          const where = [
            group.scheduled_at && formatSchedule(group.scheduled_at),
            locations.find((l) => l.id === group.location_id)?.name,
          ]
            .filter(Boolean)
            .join(', ')
          return (
            <li key={group.id}>
              <button
                type="button"
                disabled={!onOpenGroup}
                onClick={() => onOpenGroup?.(group.id)}
                className={`w-full border-2 border-black text-left enabled:hover:bg-mist ${mine ? 'border-ochre' : ''}`}
              >
                <div
                  className={`flex items-baseline justify-between gap-3 px-3 py-2 ${
                    mine ? 'bg-ochre text-white' : 'bg-black text-white'
                  }`}
                >
                  <span className="font-display text-[26px] leading-none font-extrabold">Partie {group.label}</span>
                  <span className="text-[13px]">{group.status === 'played' ? 'Jouée' : where || 'Horaire à proposer'}</span>
                </div>
                <ol>
                  {ranking.map((id) => {
                    const rank = group.players.find((p) => p.player_id === id)?.rank ?? null
                    const qualified = rank !== null && rank <= group.qualifiers
                    return (
                      <li
                        key={id}
                        className={`flex min-h-11 items-center gap-2 border-t border-black px-3 ${
                          id === highlightPlayerId ? 'bg-ochre-tint font-bold' : ''
                        }`}
                      >
                        <span className="w-5 shrink-0 font-display text-[18px] font-black">{rank ?? ''}</span>
                        <span className={`min-w-0 flex-1 truncate ${qualified ? 'font-bold' : rank !== null ? 'text-muted' : ''}`}>
                          {name(id)}
                        </span>
                        {qualified && <span className="text-[12px] font-semibold">Qualifié</span>}
                      </li>
                    )
                  })}
                </ol>
              </button>
            </li>
          )
        })}
      </ul>
      {directs.length > 0 && (
        <p className="border-t-2 border-black pt-3 text-[15px]">
          Qualifié{directs.length > 1 ? 's' : ''} directement au tableau final (tirage au sort) :{' '}
          <span className="font-semibold">{directs.map(name).join(', ')}</span>
        </p>
      )}
    </div>
  )
}
