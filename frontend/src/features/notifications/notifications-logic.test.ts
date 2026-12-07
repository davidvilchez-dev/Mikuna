import { describe, expect, it } from 'vitest'
import { UNREAD_POLL_MS, badgeText, formatNoticeTime, noticeCode, noticeStatus, noticeTarget, noticeText } from './notifications-logic'

describe('badgeText', () => {
  it('no muestra insignia sin avisos sin leer', () => {
    expect(badgeText(0)).toBe('')
    expect(badgeText(-1)).toBe('')
  })

  it('muestra la cantidad y topa en 99+', () => {
    expect(badgeText(3)).toBe('3')
    expect(badgeText(99)).toBe('99')
    expect(badgeText(100)).toBe('99+')
  })
})

describe('noticeTarget', () => {
  it('lleva a cada rol a la pantalla donde ve el pedido', () => {
    expect(noticeTarget('CUSTOMER', 'abc')).toBe('/pedido/abc')
    expect(noticeTarget('RESTAURANT', 'abc')).toBe('/mi-restaurante/pedidos')
    expect(noticeTarget('COURIER', 'abc')).toBe('/repartidor/entregas')
    expect(noticeTarget(null, 'abc')).toBe('/mi-cuenta')
  })
})

describe('UNREAD_POLL_MS y formatNoticeTime', () => {
  it('sondea cada 15 s', () => {
    expect(UNREAD_POLL_MS).toBe(15_000)
  })

  it('devuelve vacío con una fecha inválida', () => {
    expect(formatNoticeTime('x')).toBe('')
    expect(formatNoticeTime('2026-11-18T12:00:00Z')).not.toBe('')
  })
})

describe('fila de un pedido', () => {
  const orderId = '00000000-0000-0000-0000-00000000a3f2'

  it('muestra el código corto y el estado', () => {
    expect(noticeCode(orderId)).toBe('#A3F2')
    expect(noticeStatus('PICKED_UP')).toBe('En camino')
  })

  it('no repite el código dentro del mensaje', () => {
    expect(noticeText('Tu pedido #A3F2 va en camino', orderId)).toBe('Tu pedido va en camino')
  })

  it('distingue hoy, ayer y fechas anteriores', () => {
    const now = new Date(2026, 11, 7, 15, 0)
    expect(formatNoticeTime(new Date(2026, 11, 7, 12, 40).toISOString(), now)).toContain('40')
    expect(formatNoticeTime(new Date(2026, 11, 6, 23, 0).toISOString(), now)).toBe('ayer')
    expect(formatNoticeTime(new Date(2026, 11, 1, 9, 0).toISOString(), now)).toContain('26')
  })
})
