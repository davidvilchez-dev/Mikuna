import type { Role } from '../auth/auth-api'
import type { NotificationType } from './notifications-api'

/** El contador de avisos sin leer se renueva cada 15 s mientras la pestaña esté visible. */
export const UNREAD_POLL_MS = 15_000

/** Texto de la insignia: sin cantidad con 0 avisos y tope «99+» para no desbordar la cabecera. */
export function badgeText(unread: number): string {
  if (unread <= 0) return ''
  return unread > 99 ? '99+' : String(unread)
}

/** Pantalla donde cada rol ve el pedido de un aviso. */
export function noticeTarget(role: Role | null, orderId: string): string {
  if (role === 'CUSTOMER') return '/pedido/' + orderId
  if (role === 'RESTAURANT') return '/mi-restaurante/pedidos'
  if (role === 'COURIER') return '/repartidor/entregas'
  return '/mi-cuenta'
}

const STATUS_LABELS: Record<NotificationType, string> = {
  NEW_ORDER: 'Nuevo pedido',
  ACCEPTED: 'Aceptado',
  REJECTED: 'Rechazado',
  CANCELLED: 'Cancelado',
  PREPARING: 'En preparación',
  READY: 'Listo',
  ASSIGNED: 'Asignado',
  PICKED_UP: 'En camino',
  DELIVERED: 'Entregado',
}

/** Estado que muestra la fila de un pedido en la bandeja. */
export function noticeStatus(type: NotificationType): string {
  return STATUS_LABELS[type]
}

/** Mismo código corto que usan los mensajes del servidor: # y los 4 últimos caracteres del id. */
export function noticeCode(orderId: string): string {
  return '#' + orderId.replaceAll('-', '').slice(-4).toUpperCase()
}

/** El código ya va en el título de la fila: se quita del mensaje para no repetirlo. */
export function noticeText(message: string, orderId: string): string {
  return message.replace(' ' + noticeCode(orderId), '')
}

/** Hoy muestra la hora, el día anterior «ayer» y lo demás la fecha. */
export function formatNoticeTime(iso: string, now: Date = new Date()): string {
  const date = new Date(iso)
  if (Number.isNaN(date.getTime())) return ''
  const yesterday = new Date(now)
  yesterday.setDate(now.getDate() - 1)
  if (date.toDateString() === now.toDateString()) return date.toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' })
  if (date.toDateString() === yesterday.toDateString()) return 'ayer'
  return date.toLocaleDateString('es-PE', { day: '2-digit', month: '2-digit', year: '2-digit' })
}
