import { describe, expect, it } from 'vitest'
import { expectedQualificationMatches, lateEntryAlerts, lateEntryCountProblem, stageOutlook, type TournamentShape } from './lateEntry.ts'

const miniPong = (players: number): TournamentShape => ({ players, wins: 1, losses: 2, stage: 'preliminary' })
const darts = (players: number): TournamentShape => ({
  players,
  wins: 1,
  losses: 2,
  stage: 'groups',
  groupSize: 3,
  groupQualifiers: 2,
})

describe('suite du tournoi (doc 08)', () => {
  it('matchs de qualification : round 1 + repêchage', () => {
    expect(expectedQualificationMatches(32, 1, 2)).toBe(24)
    expect(expectedQualificationMatches(33, 1, 2)).toBe(24)
    expect(expectedQualificationMatches(36, 1, 2)).toBe(27)
  })

  it('mini-pong : 32 joueurs → 24 qualifiés, tableau de 32, 47 matchs', () => {
    expect(stageOutlook(miniPong(32))).toMatchObject({ qualifiers: 24, bracketSize: 32, encounters: 47 })
    expect(stageOutlook(miniPong(33))).toMatchObject({ qualifiers: 25, encounters: 48 })
    expect(stageOutlook(miniPong(35))).toMatchObject({ qualifiers: 27, encounters: 51 })
  })

  it('fléchettes : 32 joueurs → 8 parties à 3, 47 rencontres ; 36 → tableau de 16, 50 rencontres', () => {
    expect(stageOutlook(darts(32))).toMatchObject({ toBracket: 16, bracketSize: 16, directs: 0, encounters: 47 })
    expect(stageOutlook(darts(36))).toMatchObject({
      toBracket: 16,
      layoutLabel: '5 parties à 3 + 3 parties à 4',
      encounters: 50,
    })
    expect(stageOutlook(darts(13))).toMatchObject({ directs: 1, toBracket: 7, bracketByes: 1 })
  })
})

describe('alertes de l’ajout', () => {
  const alerts = (before: TournamentShape, after: TournamentShape) =>
    lateEntryAlerts(stageOutlook(before), stageOutlook(after), before.stage)

  it('mini-pong : seuils où le tableau gagne un tour (10→11, 21→22, 42→43)', () => {
    expect(alerts(miniPong(10), miniPong(11)).filter((a) => a.level === 'warning').map((a) => a.text)).toEqual([
      'Le tableau final passe de 8 à 16 places : un tour de plus.',
    ])
    expect(alerts(miniPong(21), miniPong(22)).some((a) => a.text.includes('de 16 à 32'))).toBe(true)
    const big = alerts(miniPong(42), miniPong(43))
    expect(big[0].level).toBe('strong')
    expect(big[0].text).toContain('au-delà du format optimisé')
    expect(alerts(miniPong(41), miniPong(42)).some((a) => a.level !== 'info')).toBe(false)
  })

  it('toujours le nombre de rencontres en plus', () => {
    expect(alerts(miniPong(32), miniPong(33)).at(-1)).toEqual({
      level: 'info',
      text: '+1 rencontre sur tout le tournoi (47 → 48).',
    })
    expect(alerts(miniPong(32), miniPong(34)).at(-1)?.text).toBe('+3 rencontres sur tout le tournoi (47 → 50).')
  })

  it('fléchettes : qualifié direct et exempt qui apparaissent', () => {
    const list = alerts(darts(12), darts(13))
    expect(list.filter((a) => a.level === 'warning').map((a) => a.text)).toEqual([
      'Qualifiés directs : 0 → 1 (tirés au sort parmi les gagnants du round 1).',
    ])
    expect(list.some((a) => a.text.startsWith('Répartition proposée : 3 parties à 3 + 1 qualifié direct'))).toBe(true)
  })

  it('fléchettes : 16 → 17 joueurs, répartition changée sans avertissement', () => {
    expect(alerts(darts(16), darts(17)).some((a) => a.level !== 'info')).toBe(false)
  })
})

describe('nombre de joueurs ajoutés', () => {
  it('exempt présent : nombre impair', () => {
    expect(lateEntryCountProblem(1, true)).toBeNull()
    expect(lateEntryCountProblem(3, true)).toBeNull()
    expect(lateEntryCountProblem(2, true)).toContain('nombre impair')
  })
  it('pas d’exempt : nombre pair', () => {
    expect(lateEntryCountProblem(2, false)).toBeNull()
    expect(lateEntryCountProblem(1, false)).toContain('nombre pair')
    expect(lateEntryCountProblem(0, false)).toBeNull()
  })
})
