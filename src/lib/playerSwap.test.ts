import { describe, expect, it } from 'vitest'
import { swappablePlayers, swapPreview, type Round1Match } from './playerSwap.ts'

const round1: Round1Match[] = [
  { id: 'm1', status: 'played', home_player_id: 'a', away_player_id: 'b' },
  { id: 'm2', status: 'pending', home_player_id: 'c', away_player_id: 'd' },
  { id: 'm3', status: 'pending', home_player_id: 'e', away_player_id: 'f' },
  { id: 'm4', status: 'bye', home_player_id: 'g', away_player_id: null },
]

describe('échange de joueurs au round 1', () => {
  it('seuls les joueurs qui n’ont pas joué sont proposés (exempté compris)', () => {
    expect(swappablePlayers(round1)).toEqual(['c', 'd', 'e', 'f', 'g'])
  })

  it('deux matchs à jouer : chacun hérite de l’adversaire de l’autre', () => {
    expect(swapPreview(round1, 'c', 'f')).toEqual({
      ok: true,
      opponentOfA: 'e',
      opponentOfB: 'd',
    })
  })

  it('avec l’exempté : l’exempté joue, l’autre devient exempté', () => {
    expect(swapPreview(round1, 'g', 'd')).toEqual({
      ok: true,
      opponentOfA: 'c',
      opponentOfB: null,
    })
    expect(swapPreview(round1, 'd', 'g')).toEqual({
      ok: true,
      opponentOfA: null,
      opponentOfB: 'c',
    })
  })

  it('refus : même joueur, même match, premier match joué', () => {
    expect(swapPreview(round1, 'c', 'c').ok).toBe(false)
    expect(swapPreview(round1, 'c', 'd').ok).toBe(false)
    expect(swapPreview(round1, 'a', 'c').ok).toBe(false)
    expect(swapPreview(round1, '', 'c').ok).toBe(false)
  })
})
