import { describe, expect, it } from 'vitest'
import { isRepechageDrawn, repechageDrawState, type RepechageInputMatch } from './repechage.ts'

const round1 = (status: RepechageInputMatch['status'], linked = false): RepechageInputMatch => ({
  round: 1,
  status,
  loserNextMatchId: linked ? 'r' : null,
})
const base = { wins: 1, losses: 2, pairing: 'end_of_round' as const }

describe('tirage du repêchage pendant le round 1', () => {
  it('4 matchs dont 1 joué : 2 matchs de repêchage, 1 perdant déjà connu', () => {
    const matches = [round1('played'), round1('pending'), round1('pending'), round1('pending'), round1('bye')]
    expect(repechageDrawState({ ...base, matches })).toEqual({ kind: 'available', matches: 2, bye: false, losersKnown: 1 })
  })

  it('nombre impair de matchs : une case exempte (comptée dans les matchs)', () => {
    const matches = [round1('pending'), round1('walkover'), round1('pending'), round1('bye')]
    expect(repechageDrawState({ ...base, pairing: 'manual', matches })).toEqual({
      kind: 'available',
      matches: 2,
      bye: true,
      losersKnown: 1,
    })
  })

  it('masqué au fil de l’eau, avec d’autres réglages ou une fois le repêchage commencé', () => {
    const matches = [round1('pending'), round1('pending')]
    expect(repechageDrawState({ ...base, pairing: 'continuous', matches })).toEqual({ kind: 'hidden' })
    expect(repechageDrawState({ ...base, wins: 2, matches })).toEqual({ kind: 'hidden' })
    expect(repechageDrawState({ ...base, losses: 3, matches })).toEqual({ kind: 'hidden' })
    expect(
      repechageDrawState({ ...base, matches: [...matches, { round: 2, status: 'pending', loserNextMatchId: null }] }),
    ).toEqual({ kind: 'hidden' })
  })

  it('déjà tiré : un match du round 1 envoie son perdant au repêchage', () => {
    const matches = [round1('pending', true), round1('played', true), { round: 2, status: 'pending' as const, loserNextMatchId: null }]
    expect(isRepechageDrawn(matches)).toBe(true)
    expect(repechageDrawState({ ...base, matches })).toEqual({ kind: 'drawn' })
    expect(isRepechageDrawn([round1('pending')])).toBe(false)
  })
})
