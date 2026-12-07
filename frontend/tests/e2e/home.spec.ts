import { expect, test } from '@playwright/test'

const description = 'Descubre restaurantes cerca de ti y disfruta tus favoritos sin salir de casa.'

test.describe('US1 — inicio público', () => {
  test('presenta la marca y la propuesta exacta sin pedir acceso', async ({ page }) => {
    await page.goto('/')
    await expect(page).toHaveTitle('Mikuna — Tu antojo, en camino.')
    await expect(page.locator('html')).toHaveAttribute('lang', 'es')
    await expect(page.getByRole('banner').getByRole('link', { name: 'Mikuna, ir al inicio' })).toBeVisible()
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tu antojo, en camino.')
    await expect(page.getByText(description, { exact: true })).toBeVisible()
    await expect(page.getByRole('search', { name: 'Buscar restaurantes por dirección' })).toBeVisible()
    await expect(page.getByLabel('Tu dirección o distrito')).toBeVisible()
    await expect(page.getByRole('button', { name: 'Ver restaurantes', exact: true })).toBeVisible()
    await expect(page.locator('#presentacion').getByRole('link', { name: 'Crear cuenta', exact: true })).toBeVisible()
    await expect(page.getByRole('dialog')).toHaveCount(0)
  })

  test('carga tres alimentos independientes en la composición', async ({ page }) => {
    await page.goto('/')
    const composition = page.getByTestId('food-composition')
    await expect(composition).toBeVisible()
    for (const id of ['wings', 'pizzaWhole', 'heroBurger']) {
      const image = composition.locator('img[data-asset="' + id + '"]')
      await expect(image).toBeVisible()
      await expect.poll(() => image.evaluate((element: HTMLImageElement) => element.naturalWidth)).toBeGreaterThan(0)
    }
  })
})


const categoryNames = ['Hamburguesas', 'Pollo', 'Pizza', 'Comida peruana', 'Postres', 'Bebidas']

test.describe('US2 — categorías', () => {
  test('muestra seis categorías específicas y termina en ellas', async ({ page }) => {
    await page.goto('/')
    const section = page.getByTestId('categories')
    await expect(section.getByRole('heading', { level: 2 })).toHaveText('¿Qué se te antoja hoy?')
    await expect(section.locator('[data-category-label]')).toHaveText(categoryNames)
    await expect(section.getByRole('button')).toHaveCount(0)
    for (const name of categoryNames) {
      const card = section.locator('.category-card', { hasText: name })
      await card.scrollIntoViewIfNeeded()
      const image = card.locator('img')
      await expect.poll(() => image.evaluate((element: HTMLImageElement) => element.naturalWidth)).toBeGreaterThan(0)
    }
    await expect(section.locator('[data-asset="categoryBurger"]')).toHaveCount(1)
  })

  test('las categorías son solo visuales: no son botones ni muestran avisos', async ({ page }) => {
    await page.goto('/')
    const section = page.getByTestId('categories')
    await expect(section.getByRole('button')).toHaveCount(0)
    await expect(section.getByRole('link')).toHaveCount(0)
    const url = page.url()
    await section.locator('.category-card', { hasText: 'Comida peruana' }).click()
    expect(page.url()).toBe(url)
    await expect(page.getByTestId('coming-soon-notice')).toHaveCount(0)
  })
})

test.describe('US3 — navegación y avisos', () => {
  test('el logo vuelve al comienzo', async ({ page }) => {
    await page.goto('/')
    await page.evaluate(() => window.scrollTo(0, document.body.scrollHeight))
    await page.getByRole('link', { name: 'Mikuna, ir al inicio' }).click()
    await expect.poll(() => page.evaluate(() => scrollY)).toBe(0)
  })

  test('el panel usa teclado, cierra y se restablece al cambiar de ancho', async ({ page }) => {
    await page.goto('/')
    const toggle = page.locator('[data-mobile-menu-toggle]')
    if ((page.viewportSize()?.width ?? 1536) >= 1280) {
      await expect(toggle).toBeHidden()
      return
    }
    await toggle.focus()
    await page.keyboard.press('Enter')
    await expect(toggle).toHaveAttribute('aria-expanded', 'true')
    await expect(page.getByRole('navigation', { name: 'Navegación principal' }).getByRole('link', { name: 'Restaurantes', exact: true })).toBeVisible()
    await page.keyboard.press('Escape')
    await expect(toggle).toHaveAttribute('aria-expanded', 'false')
    await expect(toggle).toBeFocused()
    await toggle.click()
    await page.setViewportSize({ width: 1536, height: 1024 })
    // El navegador avisa del cambio de ancho al dibujar: si se achica de inmediato, el paso por escritorio se pierde.
    await expect(toggle).toHaveAttribute('aria-expanded', 'false')
    await page.setViewportSize({ width: 390, height: 844 })
    await expect(toggle).toHaveAttribute('aria-expanded', 'false')
  })

})

test.describe('US4 — adaptación y fallos', () => {
  test('conserva columnas, contenido y áreas activables sin overflow', async ({ page }) => {
    await page.goto('/')
    const width = page.viewportSize()?.width ?? 1536
    const expectedColumns = width >= 1280 ? 6 : width >= 768 ? 3 : 2
    const grid = page.getByTestId('category-grid')
    const columns = await grid.evaluate((element) => getComputedStyle(element).gridTemplateColumns.split(' ').length)
    expect(columns).toBe(expectedColumns)
    const geometry = await page.evaluate(() => ({
      viewport: innerWidth,
      document: document.documentElement.scrollWidth,
      controls: Array.from(document.querySelectorAll<HTMLElement>('button, a[href]'))
        .filter((element) => element.getClientRects().length > 0)
        .map((element) => ({ name: element.textContent, width: element.getBoundingClientRect().width, height: element.getBoundingClientRect().height })),
    }))
    expect(geometry.document).toBeLessThanOrEqual(geometry.viewport)
    for (const control of geometry.controls) {
      expect(control.width, control.name ?? '').toBeGreaterThanOrEqual(44)
      expect(control.height, control.name ?? '').toBeGreaterThanOrEqual(44)
    }
    for (const image of await page.getByTestId('categories').locator('img').all()) {
      await image.scrollIntoViewIfNeeded()
      await expect.poll(() => image.evaluate((element: HTMLImageElement) => element.naturalWidth)).toBeGreaterThan(0)
    }
    await page.evaluate(() => window.scrollTo(0, 0))
    await page.screenshot({ path: test.info().outputPath('inicio.png'), fullPage: true })
  })

  test('respeta la paleta de marca', async ({ page }) => {
    await page.goto('/')
    const colors = await page.evaluate(() => ({
      hero: getComputedStyle(document.querySelector('#presentacion')!).backgroundColor,
      title: getComputedStyle(document.querySelector('h1')!).color,
      orange: getComputedStyle(document.querySelector('.header-cta')!).backgroundColor,
      categories: getComputedStyle(document.querySelector('#categorias')!).backgroundColor,
    }))
    expect(colors).toEqual({
      hero: 'rgb(255, 255, 255)', title: 'rgb(17, 9, 76)',
      orange: 'rgb(239, 80, 2)', categories: 'rgb(255, 255, 255)',
    })
  })

  test('el buscador de dirección valida y avisa', async ({ page }) => {
    await page.goto('/')
    await page.getByRole('button', { name: 'Ver restaurantes', exact: true }).click()
    await expect(page.getByRole('alert')).toContainText('Escribe tu dirección o tu distrito')
    await page.getByLabel('Tu dirección o distrito').fill('Jr. Inexistente 123, Ciudad Lejana')
    await expect(page.getByRole('alert')).toHaveCount(0)
  })

  test('sigue siendo utilizable cuando fallan todas las imágenes', async ({ page }) => {
    await page.route(/\.png(?:\?|$)/, (route) => route.abort())
    await page.goto('/')
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tu antojo, en camino.')
    await expect(page.getByText(description, { exact: true })).toBeVisible()
    await expect(page.getByTestId('categories').locator('[data-category-label]')).toHaveText(categoryNames)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  })
})
