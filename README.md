# Mikuna

[![Backend](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/backend.yml/badge.svg)](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/backend.yml)
[![Frontend](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/frontend.yml/badge.svg)](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/frontend.yml)
[![E2E](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/e2e.yml/badge.svg)](https://github.com/davidvilchez-dev/Mikuna/actions/workflows/e2e.yml)

Plataforma web de delivery multirestaurante para Ayacucho. Los clientes buscan restaurantes, arman su carrito, pagan
con tarjeta (Stripe en modo de pruebas) o en efectivo y siguen su pedido. Los restaurantes gestionan su carta y sus
pedidos, los repartidores reciben entregas y el administrador supervisa la plataforma. Incluye un asistente de
recomendaciones con Google Gemini.

## Stack

| Capa | Tecnologías |
|------|-------------|
| Backend | Java 25, Spring Boot 4.1, Spring Security (JWT), Spring Data JPA, Flyway, Caffeine y Redis (opcional) |
| Frontend | React 19, TypeScript 6, Vite 8, Tailwind CSS 4, React Router, Leaflet, Stripe.js |
| Base de datos | PostgreSQL |
| Servicios externos | Stripe (pruebas), Cloudinary, Google Gemini, OpenStreetMap |
| Pruebas | JUnit 5, Vitest, Playwright, k6 |
| CI | GitHub Actions |

## Estructura del repositorio

| Carpeta | Contenido |
|---------|-----------|
| [`backend/`](backend/) | API REST: un paquete por dominio (auth, catalog, cart, order, payment, delivery, notification, history, admin, assistant) |
| [`frontend/`](frontend/) | Aplicación web con las pantallas de cliente, restaurante, repartidor y administrador |
| [`specs/`](specs/) | Una especificación por funcionalidad (001 a 015): spec, plan, tareas, contratos y checklist |
| [`.specify/`](.specify/) | Desarrollo guiado por especificaciones (Spec Kit): constitución y plantillas |
| [`load-tests/`](load-tests/) | Pruebas de carga con k6 y el análisis de resultados ([RESUMEN.md](load-tests/reports/RESUMEN.md)) |
| [`.github/workflows/`](.github/workflows/) | Pipelines de backend, frontend y E2E |

## Ejecutar en local

Requisitos: Java 25, Node 24.14.0, pnpm 12.4.2 y PostgreSQL.

**1. Backend** (puerto 8080):

```powershell
cd backend
copy .env.example .env      # completar la base de datos, el secreto JWT y las claves de prueba
.\mvnw.cmd spring-boot:run
```

Flyway crea el esquema al arrancar. Con el perfil `redis` (`SPRING_PROFILES_ACTIVE=redis`) la caché y los límites de
uso se comparten entre varias instancias.

**2. Frontend** (Vite redirige `/api` al backend):

```powershell
cd frontend
pnpm install --frozen-lockfile
pnpm dev
```

## Pruebas

| Tipo | Comando | Dónde |
|------|---------|-------|
| Unitarias e integración del backend | `.\mvnw.cmd verify` | `backend/` |
| Unitarias del frontend con cobertura | `pnpm test:coverage` | `frontend/` |
| E2E de la portada | `pnpm test:e2e` | `frontend/` |
| E2E de flujos completos con backend real | `pnpm test:e2e:flujos` | `frontend/` ([guía](frontend/tests/e2e/flujos/README.md)) |
| Humo, carga y estrés | `k6 run smoke.js` (también `load.js` y `stress.js`) | `load-tests/` ([guía](load-tests/README.md)) |

Los tres pipelines de GitHub Actions corren en cada pull request y en cada push a `main`.

## Cómo se desarrolla

Cada funcionalidad sigue el flujo de Spec Kit: `specify` → `plan` → `tasks` → `implement`, siempre dentro de las
reglas de la [constitución](.specify/memory/constitution.md). La carpeta de cada spec documenta qué se pidió, cómo se
diseñó y qué tareas se completaron.
