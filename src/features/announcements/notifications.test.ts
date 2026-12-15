import { describe, expect, it } from 'vitest'
import {
  byeCancelledNotificationText,
  opponentChangedNotificationText,
  qualificationNotificationText,
  rankedNotificationText,
  type AppNotification,
} from './api.ts'

const base: AppNotification = {
  id: 'n1',
  kind: 'ranked_match',
  announcement_id: null,
  ranked_match_id: 'r1',
  match_id: null,
  match: null,
  created_at: '2026-11-24T10:00:00Z',
  read_at: null,
  elo_delta: -12,
  recipient_won: false,
  actor_id: 'julien',
  actor: { full_name: 'Julien' },
  announcement: null,
  ranked_match: {
    discipline: 'darts',
    home: { full_name: 'Julien', profile_id: 'julien' },
    away: { full_name: 'Sim', profile_id: 'sim' },
  },
}

describe('notification de match classé', () => {
  it('saisie par l’adversaire', () => {
    expect(rankedNotificationText(base, 'sim')).toBe('Julien a enregistré sa victoire contre toi (−12 Elo)')
    expect(rankedNotificationText({ ...base, recipient_won: true, elo_delta: 9 }, 'sim')).toBe(
      'Julien a enregistré sa défaite contre toi (+9 Elo)',
    )
  })

  it('saisie par l’admin pour les deux joueurs', () => {
    expect(
      rankedNotificationText({ ...base, actor_id: 'admin', actor: { full_name: 'Admin' }, recipient_won: true, elo_delta: 15 }, 'sim'),
    ).toBe('Admin a enregistré ta victoire contre Julien (+15 Elo)')
  })

  it('annonce : pas de texte de match classé', () => {
    expect(rankedNotificationText({ ...base, kind: 'announcement', ranked_match: null }, 'sim')).toBeNull()
  })
})

describe('notification d’exemption retirée', () => {
  const bye: AppNotification = {
    ...base,
    kind: 'bye_cancelled',
    ranked_match_id: null,
    ranked_match: null,
    match_id: 'm1',
    match: {
      tournament_id: 't1',
      status: 'pending',
      tournament: { name: 'Mini-pong de décembre' },
      home: { full_name: 'Nouveau joueur', profile_id: null },
      away: { full_name: 'Sim', profile_id: 'sim' },
    },
  }

  it('nomme le tournoi et le nouvel adversaire', () => {
    expect(byeCancelledNotificationText(bye, 'sim')).toBe(
      'Tu n’es plus exempté au round 1 de « Mini-pong de décembre » : tu affrontes Nouveau joueur.',
    )
  })

  it('repêchage tiré d’avance : exemption du repêchage retirée, adversaire encore inconnu', () => {
    const match = { ...bye.match!, round: { round_number: 2 }, home: null }
    expect(byeCancelledNotificationText({ ...bye, match }, 'sim')).toBe(
      'Tu n’es plus exempté au repêchage de « Mini-pong de décembre » : tu affrontes le perdant d’un nouveau match du round 1.',
    )
  })

  it('match supprimé depuis : texte générique ; autre type : rien', () => {
    expect(byeCancelledNotificationText({ ...bye, match: null }, 'sim')).toBe(
      'Tu n’es plus exempté au round 1 : un nouveau joueur a été ajouté.',
    )
    expect(byeCancelledNotificationText(base, 'sim')).toBeNull()
  })
})

describe('notification d’adversaire changé (échange de joueurs)', () => {
  const changed: AppNotification = {
    ...base,
    kind: 'opponent_changed',
    ranked_match_id: null,
    ranked_match: null,
    match_id: 'm2',
    match: {
      tournament_id: 't1',
      status: 'pending',
      tournament: { name: 'Fléchettes de décembre' },
      home: { full_name: 'Sim', profile_id: 'sim' },
      away: { full_name: 'Alice Martin', profile_id: 'alice' },
    },
  }
  const match = changed.match as NonNullable<AppNotification['match']>

  it('nomme le tournoi et le nouvel adversaire', () => {
    expect(opponentChangedNotificationText(changed, 'sim')).toBe(
      'Ton adversaire au round 1 de « Fléchettes de décembre » a changé : tu affrontes Alice Martin.',
    )
    expect(qualificationNotificationText(changed, 'alice')).toBe(
      'Ton adversaire au round 1 de « Fléchettes de décembre » a changé : tu affrontes Sim.',
    )
  })

  it('devenu exempté ; match supprimé ; autre type', () => {
    expect(opponentChangedNotificationText({ ...changed, match: { ...match, status: 'bye', away: null } }, 'sim')).toBe(
      'Tu es maintenant exempté au round 1 de « Fléchettes de décembre » (échange par l’admin).',
    )
    expect(opponentChangedNotificationText({ ...changed, match: null }, 'sim')).toBe(
      'Ton match du round 1 a changé : l’admin a échangé des joueurs.',
    )
    expect(opponentChangedNotificationText(base, 'sim')).toBeNull()
  })
})
