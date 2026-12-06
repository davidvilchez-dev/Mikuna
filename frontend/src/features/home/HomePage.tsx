import { useEffect, useRef } from 'react'
import { categories } from './home-content'
import { CategorySection } from './components/CategorySection'
import { HeroSection } from './components/HeroSection'
import { PartnerBanners } from './components/PartnerBanners'
import { SiteHeader } from './components/SiteHeader'
import { SiteFooter } from './components/SiteFooter'
import '../public-pages/public-pages.css'
import '../public-pages/continuous-home.css'

export function HomePage() {
  const menuToggleRef = useRef<HTMLButtonElement | null>(null)
  const mainRef = useRef<HTMLElement | null>(null)
  useEffect(() => { window.scrollTo(0, 0) }, [])

  return (
    <div className="continuous-site">
      <a className="skip-to-content" href="#contenido" onClick={(event) => { event.preventDefault(); mainRef.current?.focus() }}>Saltar al contenido</a>
      <SiteHeader menuToggleRef={menuToggleRef} />
      <main id="contenido" ref={mainRef} tabIndex={-1} className="public-main">
        <section id="inicio" className="screen-panel home-panel" aria-labelledby="titulo-principal" tabIndex={-1}>
          <HeroSection />
          <CategorySection categories={categories} />
          <PartnerBanners />
        </section>
      </main>
      <SiteFooter />
    </div>
  )
}
